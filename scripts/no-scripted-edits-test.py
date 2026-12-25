#!/usr/bin/env python3
"""`.claude/hooks/no-scripted-edits.py`, given a Bash call's JSON as Claude Code gives it: which
commands it refuses and which it lets go.

    python3 scripts/no-scripted-edits-test.py

No command here is run, only read by the hook.
"""
import contextlib
import importlib.util
import io
import json
import os
import re
import subprocess
import sys
import tempfile
import unittest
from pathlib import Path
from unittest import mock

ROOT = Path(__file__).resolve().parent.parent
HOOK = ROOT / ".claude" / "hooks" / "no-scripted-edits.py"

REFUSED = {
    "sed": "sed -i '' 's/a/b/' CLAUDE.md",
    "sed, GNU's form, after other commands": "git status && sed -i.bak -e 's/a/b/' ./CLAUDE.md | cat",
    "sed on a glob": "sed -Ei '' 's/a/b/' docs/*.md",
    "sed under xargs": "grep -rl old docs | xargs sed -i '' 's/old/new/'",
    "sed under find": "find docs -name '*.md' -exec sed -i '' 's/a/b/' {} \\;",
    "sed in a loop's body": "for f in a b; do sed -i '' 's/a/b/' CLAUDE.md; done",
    "perl": "perl -0pi -e 's/a/b/' CLAUDE.md",
    "a redirect": "echo hello > CLAUDE.md",
    "an appending redirect": "echo hello >> docs/pr-check.md",
    "a heredoc to a new file": "cat > docs/new-page.md <<'EOF'\nhello\nEOF",
    "a heredoc in another folder": "cd docs\ncat <<EOF > new-page.md\nhello\nEOF",
    "a path from a variable": f"D={ROOT}/docs; echo hello > \"$D/new-page.md\"",
    "tee": "echo hello | tee -a CLAUDE.md",
    "a shell inside": "bash -c 'echo hello > CLAUDE.md'",
    "Python's open": "python3 -c \"open('CLAUDE.md', 'w').write('hello')\"",
    "a Python heredoc": "python3 - <<'EOF'\np = 'CLAUDE.md'\ns = open(p).read()\n"
                        "with open(p, 'w') as f:\n    f.write(s)\nEOF",
    "pathlib": "python3 <<'EOF'\nfrom pathlib import Path\nroot = Path('docs')\n"
               "(root / 'pr-check.md').write_text('hello')\nEOF",
    "Python over several files": "python3 - <<'EOF'\nfor p in ['CLAUDE.md', 'README.md']:\n"
                                 "    open(p, 'w')\nEOF",
    "Python over a glob": "python3 - <<'EOF'\nimport pathlib\n"
                          "for p in pathlib.Path('docs').rglob('*.md'):\n    p.write_text('')\nEOF",
    "a path in Python's arguments": "python3 - CLAUDE.md <<'EOF'\nimport sys\n"
                                    "open(sys.argv[1], 'w')\nEOF",
    "every path in Python's arguments": "python3 - CLAUDE.md <<'EOF'\nimport sys\n"
                                        "for p in sys.argv[1:]:\n    open(p, mode='w')\nEOF",
    "a path Python puts together": "python3 - <<'EOF'\nfolder, name = 'docs', 'pr-check'\n"
                                   "open(f'{folder}/' + name + '.md', 'a')\nEOF",
    "Path.open": "python3 - <<'EOF'\nfrom pathlib import Path\nPath('CLAUDE.md').open('w')\nEOF",
    "after a subshell that went elsewhere": "(cd /tmp && ls); echo hello > CLAUDE.md",
    "sed on what git lists": "git ls-files '*.md' | head -3 | xargs sed -i '' 's/a/b/'",
    "Python that builds on its own path": "python3 - <<'EOF'\np = 'docs/pr-check'\np = p + '.md'\n"
                                          "open(p, 'w')\nEOF",
    "Python's glob module":"python3 - <<'EOF'\nimport glob\n"
                            "[open(p, 'w') for p in sorted(glob.glob('docs/*.md'))]\nEOF",
}

ALLOWED = {
    "a write to .slices/": "mkdir -p .slices && cat > .slices/plan.md <<'EOF'\nsed -i x CLAUDE.md\n"
                           "echo > CLAUDE.md\nEOF",
    "a write to .build/": "scripts/test.sh > .build/test.log 2>&1",
    "a write outside the repo": "echo hello > /tmp/note.md; sed -i '' 's/a/b/' /tmp/note.md",
    "a write to a path it can't tell": "echo hello > \"$NOT_SET_ANYWHERE/note.md\"",
    "nowhere": "scripts/lint.sh > /dev/null 2>&1 || echo failed >&2",
    "a quoted >": "grep -n '>' CLAUDE.md; grep \"a > b\" CLAUDE.md; echo \\> CLAUDE.md",
    "a comparison": "[[ a > CLAUDE.md ]] && echo $((3 > 2)); until ((SECONDS>end)); do sleep 1; done",
    "a committed version put back": "git show origin/main:CLAUDE.md > CLAUDE.md",
    "a comment": "ls # > CLAUDE.md",
    "a commit message about it": "git commit -m \"Say sed -i '' x CLAUDE.md > CLAUDE.md\"",
    "a PR body on stdin": "gh pr create --body-file - <<'BODY'\n> CLAUDE.md\nsed -i '' x CLAUDE.md\n"
                          "BODY",
    "a commit message from a heredoc": "git commit -m \"$(cat <<'EOF'\nRename the \"Log -> Finish\" step, "
                                       "it's (now\nEOF\n)\" && git status",
    "sed under find and xargs, outside the repo": "find /tmp/x -name '*.txt' | xargs sed -i '' 's/a/b/'",
    "sed under grep and xargs, in .build/": "grep -rl old .build | sort | xargs sed -i '' 's/a/b/'",
    "sed under xargs, fed by who knows": "cat .build/list | xargs sed -i '' 's/a/b/'",
    "a search for the word sed": "grep -rn sed -i CLAUDE.md",
    "a write after a cd it can't tell": "D=$(mktemp -d)\ncd \"$D\"\necho hello > note.md\ncd sub && ls > a.md",
    "a write after going back": "cd /tmp && cd - && echo hello > note.md",
    "sed that only prints":"sed -n '1,20p' CLAUDE.md",
    "sed told about -i in a pattern": "grep -rn 'sed -i' CLAUDE.md",
    "git's own": "git checkout origin/main -- CLAUDE.md && git mv README.md docs/README.md",
    "the formatter": "scripts/lint.sh --fix CLAUDE.md",
    "Python that reads": "python3 -c \"print(open('CLAUDE.md').read())\"",
    "Python that reads one file and writes elsewhere":
        "python3 - <<'EOF'\ntext = open('CLAUDE.md').read()\nopen('.slices/copy.md', 'w').write(text)\n"
        "EOF",
    "Python that uses one name for both": "python3 - <<'EOF'\np = 'CLAUDE.md'\ns = open(p).read()\n"
                                          "p = '/tmp/x'\nopen(p, 'w').write(s)\nEOF",
    "a script with a heredoc of its own":"python3 scripts/board.py <<'EOF'\nopen('CLAUDE.md', 'w')\n"
                                          "EOF",
    "Python that doesn't parse": "python3 -c \"open('CLAUDE.md', 'w'\"",
    "nothing": "",
}


SPEC = importlib.util.spec_from_file_location("no_scripted_edits", HOOK)
MODULE = importlib.util.module_from_spec(SPEC)
SPEC.loader.exec_module(MODULE)


def call(command, folder=ROOT):
    return json.dumps({"tool_name": "Bash", "tool_input": {"command": command}, "cwd": str(folder)})


def hook(command, folder=ROOT):
    """The hook's exit code and stderr, run in this process: a Python started per command took
    most of this file's time."""
    stderr = io.StringIO()
    with mock.patch.object(sys, "stdin", io.StringIO(call(command, folder))), \
            contextlib.redirect_stderr(stderr):
        return MODULE.main(), stderr.getvalue()


class Decisions(unittest.TestCase):
    def test_a_scripted_edit_is_refused_and_told_to_use_edit(self):
        for name, command in REFUSED.items():
            with self.subTest(name):
                code, stderr = hook(command)
                self.assertEqual(code, 2, stderr)
                self.assertIn("Make the change with Edit", stderr)

    def test_everything_else_goes_through_silently(self):
        for name, command in ALLOWED.items():
            with self.subTest(name):
                self.assertEqual(hook(command), (0, ""))

    def test_another_repository_is_not_its_business(self):
        with tempfile.TemporaryDirectory() as folder:
            subprocess.run(["git", "init", "-q", folder], check=True)
            self.assertEqual(hook("echo hello > note.md", folder), (0, ""))


class Wiring(unittest.TestCase):
    def test_every_agent_that_edits_runs_it_as_the_definition_says(self):
        """An agent edits when its tools name Edit, or name nothing and so are all of them. Run by
        the definitions' own command: a moved or unexecutable hook would refuse nothing."""
        commands = set()
        for path in (ROOT / ".claude" / "agents").glob("*.md"):
            definition = path.read_text()
            tools = re.search(r"^tools: (.*)$", definition, re.M)
            if tools and "Edit" not in tools[1].split(", "):
                continue
            with self.subTest(path.stem):
                command = re.search(r"^ +command: (.*no-scripted-edits.*)$", definition, re.M)
                self.assertIsNotNone(command, f"{path.name} has no hook")
                commands.add(command[1])
        self.assertTrue(commands)
        for command in commands:
            with self.subTest(command):
                result = subprocess.run(
                    ["/bin/sh", "-c", command], input=call(REFUSED["sed"]), text=True,
                    capture_output=True, env=os.environ | {"CLAUDE_PROJECT_DIR": str(ROOT)})
                self.assertEqual(result.returncode, 2, result.stderr)


if __name__ == "__main__":
    unittest.main()
