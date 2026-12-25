#!/usr/bin/env python3
"""Refuses a Bash call that edits a file git tracks, or would, where Edit or Write was meant.

A PreToolUse hook on Bash, for the `hooks:` of the agent definitions that edit. An edit from the
shell skips .claude/hooks/on-edit.sh's format, lint, and spelling check and shows no diff.
Reads the call's JSON on stdin; exits 2, with why on stderr, to refuse it, and 0 to let it go.

It refuses, on such a path: `sed -i`, `perl -pi`, a redirect, `tee`, and Python given inline
(`-c`, or a heredoc) that opens the path for writing. Ignored paths (.slices/, .build/), paths
outside this repo, and git's own commands pass. It is a reminder, not a wall: a path it can't work
out passes, and so does any call when the hook itself fails, since a refusal stops the agent.

Tests: python3 scripts/no-scripted-edits-test.py, which scripts/test.sh runs.
"""
import ast
import functools
import glob
import itertools
import json
import os
import re
import subprocess
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
OPERATOR = re.compile(r"&>>|&>|>>|>\||>&|<<<|<&|<>|&&|\|\||\|&|;;|[;|&()<>\n]")
HEREDOC = re.compile(r"<<(-?)[ \t]*(?:'([^'\n]+)'|\"([^\"\n]+)\"|\\?([\w.-]+))")
WRITES = {">", ">>", ">|", "&>", "&>>", ">&"}
SED_IN_PLACE = re.compile(r"-[Enrsulz]*i|--in-place")
IN_PLACE = {"sed": SED_IN_PLACE, "gsed": SED_IN_PLACE, "perl": re.compile(r"-[pnlaws0-7]*i")}
PYTHON = re.compile(r"python[\d.]*$")
MOST_VALUES = 50  # of one expression or glob: enough to find a tracked file among them


def until(text, mark, start):
    """Where `mark` next is in `text`, or its end."""
    found = text.find(mark, start)
    return len(text) if found < 0 else found


def lex(command):
    """The command's words and operators, as (is_operator, text, heredoc body or None)."""
    tokens, waiting = [], []
    word, quoted, i = "", False, 0

    def end_word():
        nonlocal word, quoted
        if word or quoted:
            tokens.append((False, word, None))
        word, quoted = "", False

    while i < len(command):
        c = command[i]
        heredoc = HEREDOC.match(command, i) if c == "<" and command[i:i + 3] != "<<<" else None
        if command.startswith(("$((", "(("), i) and "))" in command[i:]:  # its `>` compares
            end = command.index("))", i) + 2
            word, i = word + command[i:end], end
        elif c == "\\":
            word, i = word + command[i + 1:i + 2].replace("\n", ""), i + 2
        elif c == "'":
            end = until(command, "'", i + 1)
            word, quoted, i = word + command[i + 1:end], True, end + 1
        elif c == '"':
            i, quoted = i + 1, True
            while i < len(command) and command[i] != '"':
                if command[i] == "\\" and command[i + 1:i + 2] in ('"', "\\", "$", "`", "\n"):
                    i += 1
                word, i = word + command[i:i + 1], i + 1
            i += 1
        elif heredoc:
            end_word()
            waiting.append((len(tokens), heredoc[2] or heredoc[3] or heredoc[4], bool(heredoc[1])))
            tokens.append((True, "<<", ""))
            i = heredoc.end()
        elif c == "#" and not word and not quoted:
            i = until(command, "\n", i)
        elif OPERATOR.match(command, i):
            operator = OPERATOR.match(command, i)[0]
            if operator[0] in "<>" and word.isdigit():
                word = ""  # a file descriptor, as in 2>
            end_word()
            tokens.append((True, operator, None))
            i += len(operator)
            if operator == "\n":
                for index, delimiter, tabs in waiting:
                    body = []
                    while i < len(command):
                        end = until(command, "\n", i)
                        line, i = command[i:end], end + 1
                        if (line.lstrip("\t") if tabs else line) == delimiter:
                            break
                        body.append(line)
                    tokens[index] = (True, "<<", "\n".join(body))
                waiting = []
        elif c in " \t":
            end_word()
            i += 1
        else:
            word, i = word + c, i + 1
    end_word()
    return tokens


def simple_commands(tokens):
    """Each simple command, as (its words, the paths it redirects to, what a heredoc feeds it)."""
    words, writes, fed, i = [], [], None, 0
    while i < len(tokens):
        operator, text, body = tokens[i]
        following = tokens[i + 1] if i + 1 < len(tokens) else (True, "", None)
        if not operator:
            words.append(text)
        elif text == "<<":
            fed = body
        elif text[0] in "<>" or text.startswith("&>"):
            if not following[0]:
                # `>&2` and `>&-` name a descriptor.
                if text in WRITES and not (text == ">&" and re.fullmatch(r"\d+|-", following[1])) \
                        and "[[" not in words:
                    writes.append(following[1])
                i += 1
        else:
            yield words, writes, fed
            words, writes, fed = [], [], None
        i += 1
    yield words, writes, fed


class Shell:
    """What a command's paths mean where it runs: its folder, and the variables it sets."""

    def __init__(self, folder):
        self.folder = folder
        self.variables = dict(os.environ)

    def expand(self, word):
        """The word with its variables, or None when it holds something only a shell can tell."""
        word = re.sub(r"\$(?:\{(\w+)\}|(\w+))",
                      lambda m: self.variables.get(m[1] or m[2], m[0]), word)
        return None if "$" in word or "`" in word else os.path.expanduser(word)

    def paths(self, word):
        """The absolute paths a word names: a glob's matches, or the one path."""
        word = self.expand(word)
        if not word:
            return []
        path = os.path.join(self.folder, word)
        try:
            matches = list(itertools.islice(glob.iglob(path, recursive=True), MOST_VALUES))
        except re.error:  # a sed script with brackets, not a glob
            matches = []
        return matches or [path]


@functools.lru_cache(maxsize=None)
def repository(folder):
    """The .git folder a checkout and its worktrees share, or None outside one."""
    result = subprocess.run(
        ["git", "-C", folder, "rev-parse", "--path-format=absolute", "--git-common-dir"],
        capture_output=True, text=True)
    return os.path.realpath(result.stdout.strip()) if result.returncode == 0 else None


def tracked(path):
    """Whether git tracks the path in this repo, or would if it were added."""
    path = os.path.normpath(path)
    folder = path if os.path.isdir(path) else os.path.dirname(path)
    while not os.path.isdir(folder):
        folder = os.path.dirname(folder)
    if "/.git/" in path + "/" or path.startswith("/dev/"):
        return False
    here = repository(folder)
    if here is None or here != repository(HERE):
        return False
    ignored = subprocess.run(["git", "-C", folder, "check-ignore", "-q", path], capture_output=True)
    return ignored.returncode == 1


def python_writes(code, arguments):
    """The paths Python source opens for writing, those it spells out. `arguments` is sys.argv."""
    try:
        tree = ast.parse(code)
    except (SyntaxError, ValueError):
        return []
    assigned = {}
    for node in ast.walk(tree):
        if isinstance(node, ast.Assign):
            pairs = [(target, node.value) for target in node.targets]
        elif isinstance(node, (ast.For, ast.comprehension)):
            pairs = [(node.target, node.iter)]
        else:
            continue
        for target, value in pairs:
            if isinstance(target, ast.Name):
                assigned.setdefault(target.id, []).append(value)
            elif isinstance(target, ast.Tuple) and isinstance(value, ast.Tuple):
                for one, its in zip(target.elts, value.elts):
                    if isinstance(one, ast.Name):
                        assigned.setdefault(one.id, []).append(its)

    def joined(parts, separator):
        combinations = itertools.product(*parts)
        return [separator.join(c) for c in itertools.islice(combinations, MOST_VALUES)]

    def values(node, seen=frozenset()):
        """The strings an expression can be; none when it can't be told from the source."""
        def of(other):
            return values(other, seen)
        if isinstance(node, ast.Constant):
            return [node.value] if isinstance(node.value, str) else []
        if isinstance(node, ast.Name) and node.id not in seen:
            seen = seen | {node.id}
            return [v for value in assigned.get(node.id, []) for v in values(value, seen)]
        if isinstance(node, (ast.List, ast.Tuple, ast.Set)):
            return [v for element in node.elts for v in of(element)]
        if isinstance(node, ast.BinOp) and isinstance(node.op, (ast.Add, ast.Div)):
            return joined([of(node.left), of(node.right)], "/" if isinstance(node.op, ast.Div) else "")
        if isinstance(node, ast.JoinedStr):
            return joined([of(v.value if isinstance(v, ast.FormattedValue) else v)
                           for v in node.values], "")
        if isinstance(node, ast.Subscript) and ast.unparse(node.value) == "sys.argv":
            if isinstance(node.slice, ast.Slice):
                return arguments[1:]
            index = getattr(node.slice, "value", None)
            return arguments[index:index + 1] if isinstance(index, int) and index > 0 else []
        if isinstance(node, ast.Call):
            name = ast.unparse(node.func).rsplit(".", 1)[-1]
            if name in ("glob", "rglob") and isinstance(node.func, ast.Attribute) and node.args:
                pattern = of(node.args[0])
                if ast.unparse(node.func.value) == "glob":
                    return pattern
                return joined([of(node.func.value), pattern], "/**/" if name == "rglob" else "/")
            if name in ("Path", "str", "join", "sorted", "list") and node.args:
                return joined([of(a) for a in node.args], "/")
        return []

    written = []
    for node in ast.walk(tree):
        if not isinstance(node, ast.Call):
            continue
        method = node.func.attr if isinstance(node.func, ast.Attribute) else None
        opens = isinstance(node.func, ast.Name) and node.func.id == "open"
        if method in ("write_text", "write_bytes"):
            written += values(node.func.value)
        elif (opens and node.args) or method == "open":
            modes = node.args[1:2] if opens else node.args[:1]
            modes += [k.value for k in node.keywords if k.arg == "mode"]
            if any(re.search("[wax+]", mode) for m in modes for mode in values(m)):
                written += values(node.args[0] if opens else node.func.value)
    return written


def edits(command, shell):
    """Each path the command writes in place, as (how, path)."""
    for words, writes, fed in simple_commands(lex(command)):
        # `git show <commit>:<file> > <file>` puts back a committed version, checked already.
        for word in writes if words[:2] != ["git", "show"] else []:
            for path in shell.paths(word):
                yield "a redirect", path
        while words and re.match(r"\w+=", words[0]):
            name, _, value = words.pop(0).partition("=")
            shell.variables[name] = shell.expand(value) or f"${name}"
        while words and words[0] in ("then", "do", "else", "if", "while", "!", "{", "time", "env"):
            words.pop(0)
        if not words:
            continue
        if words[0] == "cd":
            folder = shell.expand(words[1]) if len(words) > 1 else None
            if folder:
                shell.folder = os.path.join(shell.folder, folder)
            continue
        for index, word in enumerate(words):
            name, rest = os.path.basename(word), words[index + 1:]
            in_place = IN_PLACE.get(name)
            if in_place and any(in_place.match(w) for w in rest):
                # Both edit only files that exist, so the script among the words is no path. Under
                # `xargs` and `find` the files aren't among them: judge the folder searched.
                files = [p for w in rest for p in shell.paths(w) if os.path.isfile(p)]
                if not files and words[0] == "xargs":
                    files = [shell.folder]
                elif not files and words[0] == "find" and len(words) > 1:
                    files = shell.paths(words[1])
                for path in files:
                    yield f"{name} in place", path
            elif index == 0 and name == "tee":
                for word in rest:
                    for path in shell.paths(word) if not word.startswith("-") else []:
                        yield "tee", path
            elif index == 0 and name in ("bash", "sh", "zsh") and "-c" in rest[:-1]:
                yield from edits(rest[rest.index("-c") + 1], shell)
            elif index == 0 and PYTHON.match(name):
                if "-c" in rest[:-1]:
                    at = rest.index("-c")
                    code, arguments = rest[at + 1], rest[at + 1:]
                elif fed is not None and "-" in rest:
                    code, arguments = fed, rest[rest.index("-"):]
                elif fed is not None and all(w.startswith("-") for w in rest):
                    code, arguments = fed, [""]
                else:
                    continue
                for word in python_writes(code, [shell.expand(a) or "" for a in arguments]):
                    for path in shell.paths(word):
                        yield "inline Python", path


def main():
    call = json.load(sys.stdin)
    command = (call.get("tool_input") or {}).get("command") or ""
    seen = set()
    for how, path in edits(command, Shell(call.get("cwd") or os.getcwd())):
        if path in seen:
            continue
        seen.add(path)
        if tracked(path):
            print(f"This writes {path} by {how}. Make the change with Edit, or Write for a whole "
                  "file: they run the format, lint, and spelling check and show the diff. The "
                  "command did not run; redo the rest of it without that write.", file=sys.stderr)
            return 2
    return 0


if __name__ == "__main__":
    sys.exit(main())
