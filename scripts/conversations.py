#!/usr/bin/env python3
"""The conversation in this repo's Claude Code sessions since a given time, for the retro.

    scripts/conversations.py <since> [file]
    scripts/conversations.py --retro-reply
    scripts/conversations.py --last-run [<time>]

<since> is a local date (2026-10-13, meaning midnight), a local time (2026-10-13T21:30), or a
time with an offset (2026-10-13T04:00:00Z). Prints, per session and oldest first, what the
maintainer typed (mid-turn messages included) and the text the assistant showed, with local
times. Dropped: tool calls and
their results, thinking, system reminders, skill bodies, command output, task notifications,
and messages from other sessions. A slash command shows as "/name args", and AskUserQuestion
as its questions with their option labels, then the answers and any notes. Subagents show only
as one line each: how many of their tool calls failed. Each session's heading names its
transcript, for reading around a specific moment. The night's own sessions are skipped, so a
night never reads the last one's digest: the scheduled task's (its first message opens with
`<scheduled-task name="plusplus-night"`), and the older launchd runs' (named "Nightly retro").

Reads the transcripts Claude Code keeps under ~/.claude/projects/: the folder for the main
checkout and one per worktree under .claude/worktrees/, whichever checkout this runs from, and
from the folders of the checkout's parent folders inside the home folder, the sessions that
worked in the checkout (a session started one folder up keeps its transcript there; the lead
sessions of #133 to #140 did). Files not modified since <since> are not opened. With a file, writes the conversation there
(making its folder) and prints only the first line: how many sessions, or "No sessions since".

With --retro-reply, prints instead the last reply of the newest night's session, in the main
checkout's folder or a worktree's: all the text it showed since the last message it received (a prompt or a
subagent's hand-back), API errors included, after a line with its local time. That is a
night's report, for scripts/nightly-retro.sh show. --last-run prints the main checkout's
.build/retro/last-run, the retro's last run, if any; with a time, it writes it there.
"""
import json
import re
import subprocess
import sys
from datetime import datetime, timezone
from pathlib import Path

RETRO_SESSION_TITLE = "Nightly retro"  # the launchd runs' title, before the scheduled task
NIGHT_TASK = '<scheduled-task name="plusplus-night"'  # how the night's first message opens
# Typed into no prompt, though they arrive without an origin: older sessions' agent-team
# messages, and the notice after the app quits mid-turn.
NOT_TYPED_PREFIXES = ("Another Claude session sent a message", "The app was quit while")
OUTPUT_TAGS = re.compile(r"^<(local-command-stdout|local-command-stderr|bash-stdout|bash-stderr)>")
TIMESTAMP = re.compile(r'"timestamp":"([^"]+)"')
REMINDER = re.compile(r"<system-reminder>.*?</system-reminder>", re.DOTALL)


def usage():
    print(__doc__.strip(), file=sys.stderr)
    print("\n  scripts/conversations.py 2026-10-13    # since local midnight", file=sys.stderr)
    sys.exit(2)


def parse_since(text):
    """The time, in UTC."""
    try:
        moment = datetime.fromisoformat(text.strip().replace("Z", "+00:00"))
    except ValueError:
        print(f"Not a date or time: {text!r}. Use 2026-10-13 or 2026-10-13T21:30.", file=sys.stderr)
        sys.exit(2)
    if moment.tzinfo is None:
        moment = moment.astimezone()
    return moment.astimezone(timezone.utc)


class Since:
    """The start time in the forms the filters compare: transcript timestamps are UTC strings
    ending in 'Z', which sort as times; file modification times are epoch seconds."""

    def __init__(self, moment):
        self.moment = moment
        self.stamp = moment.strftime("%Y-%m-%dT%H:%M:%S.000Z")
        self.epoch = moment.timestamp()


def local(timestamp, fmt="%H:%M"):
    moment = datetime.strptime(timestamp[:19], "%Y-%m-%dT%H:%M:%S").replace(tzinfo=timezone.utc)
    return moment.astimezone().strftime(fmt)


PROJECTS = Path.home() / ".claude" / "projects"


def main_checkout():
    script_dir = Path(__file__).resolve().parent
    git_dir = subprocess.run(
        ["git", "-C", str(script_dir), "rev-parse", "--path-format=absolute", "--git-common-dir"],
        capture_output=True, text=True, check=True,
    ).stdout.strip()
    return Path(git_dir).parent


def folder_name(path):
    """Claude Code names a project's folder after its path, with every character that is not a
    letter or digit turned into '-'."""
    return re.sub(r"[^A-Za-z0-9]", "-", str(path))


def project_folders():
    """The main checkout's transcript folder and its worktrees'."""
    name = folder_name(main_checkout())
    return [PROJECTS / name] + sorted(PROJECTS.glob(name + "--claude-worktrees-*"))


def parent_folders():
    """The transcript folders of the checkout's parent folders below the home folder, whose
    sessions count only where they worked in the checkout (worked_in)."""
    home = Path.home()
    return [PROJECTS / folder_name(parent) for parent in main_checkout().parents
            if parent != home and home in parent.parents]


def worked_in(path, checkout):
    """Whether any entry of the transcript ran with its working folder in the checkout or one of
    its worktrees."""
    cwd = re.compile(r'"cwd":"' + re.escape(str(checkout)) + r'[/"]')
    with open(path, encoding="utf-8", errors="replace") as lines:
        return any(cwd.search(line) for line in lines)


def entries(path, since):
    """The file's entries from since on, and those with no time, such as titles. A line whose
    every timestamp, nested ones included, is older is skipped before parsing: a long session's
    file is mostly old tool output."""
    with open(path, encoding="utf-8", errors="replace") as lines:
        for line in lines:
            stamps = TIMESTAMP.findall(line)
            if stamps and max(stamps) < since.stamp:
                continue
            try:
                entry = json.loads(line)
            except ValueError:
                continue
            if isinstance(entry, dict) and entry.get("timestamp", since.stamp) >= since.stamp:
                yield entry


def text_parts(content):
    if isinstance(content, str):
        return content
    parts = []
    for part in content or []:
        if part.get("type") == "text":
            parts.append(part.get("text", ""))
        elif part.get("type") == "image":
            parts.append("[image]")
        elif part.get("type") == "tool_result":
            return None
    return "\n".join(parts)


def typed(entry):
    """What the maintainer typed, or None for anything the app or an agent put in the prompt."""
    if entry.get("isMeta") or entry.get("isSidechain") or entry.get("isCompactSummary"):
        return None
    origin = (entry.get("origin") or {}).get("kind")
    if origin not in (None, "human"):
        return None
    text = text_parts(entry.get("message", {}).get("content"))
    if text is None:
        return None
    text = REMINDER.sub("", text).strip()
    if not text or text.startswith("Base directory for this skill") or OUTPUT_TAGS.match(text):
        return None
    if origin is None and text.startswith(NOT_TYPED_PREFIXES):
        return None
    command = re.search(r"<command-name>(.*?)</command-name>", text)
    if command:
        args = re.search(r"<command-args>(.*?)</command-args>", text, re.DOTALL)
        return " ".join(filter(None, [command.group(1).strip(), args and args.group(1).strip()]))
    shell = re.match(r"<bash-input>(.*?)</bash-input>", text, re.DOTALL)
    if shell:
        return "! " + shell.group(1).strip()
    return text


def queued(entry):
    """A message the maintainer typed while the assistant was mid-turn, which Claude Code keeps
    as a queued-command attachment rather than a user entry, or None. A prompt queued with an
    image attached is a list of content blocks, read like a user message's content.

    >>> queued({"attachment": {"type": "queued_command", "prompt": "Make the row taller"}})
    'Make the row taller'
    >>> queued({"attachment": {"type": "queued_command", "prompt": [
    ...     {"type": "text", "text": "Like this one"},
    ...     {"type": "image", "source": {"type": "base64", "data": "AAAA"}}]}})
    'Like this one\\n[image]'
    """
    attachment = entry.get("attachment")
    if not isinstance(attachment, dict) or attachment.get("type") != "queued_command":
        return None
    if attachment.get("commandMode", "prompt") != "prompt":
        return None
    if (attachment.get("origin") or {}).get("kind") not in (None, "human"):
        return None
    text = REMINDER.sub("", text_parts(attachment.get("prompt")) or "").strip()
    # The desktop app queues its own notices this way too.
    return None if not text or text.startswith("<ci-monitor-event>") else text


def shown(entry, asked):
    """The text the assistant showed, and the questions it asked with AskUserQuestion, one line
    each with the option labels; the ids of those questions go into asked. No thinking, no
    other tool calls."""
    message = entry.get("message", {})
    if entry.get("isSidechain") or message.get("model") == "<synthetic>":
        return None
    content = message.get("content")
    if not isinstance(content, list):
        return None
    lines = []
    for part in content:
        if part.get("type") == "text":
            lines.append(part.get("text", "").strip())
        elif part.get("type") == "tool_use" and part.get("name") == "AskUserQuestion":
            asked.add(part.get("id"))
            for question in (part.get("input") or {}).get("questions", []):
                labels = " | ".join(option.get("label", "") for option in question.get("options", []))
                lines.append(f"Asks ({question.get('header', '')}): {question.get('question', '')} [{labels}]")
    return "\n".join(line for line in lines if line) or None


def answered(entry, asked):
    """The maintainer's answers to an AskUserQuestion, one line per question, or None."""
    content = entry.get("message", {}).get("content")
    if not isinstance(content, list):
        return None
    for part in content:
        if not isinstance(part, dict) or part.get("tool_use_id") not in asked:
            continue
        result = entry.get("toolUseResult")
        if isinstance(result, dict) and result.get("answers"):
            headers = {q.get("question"): q.get("header") for q in result.get("questions", [])}
            notes = result.get("annotations") or {}
            lines = []
            for question, answer in result["answers"].items():
                note = notes.get(question)
                note = note.get("notes") if isinstance(note, dict) else None
                lines.append(f"{headers.get(question) or question}: {answer}" + (f" (note: {note})" if note else ""))
            return "\n".join(lines)
        text = text_parts(part.get("content")) or ""
        said = text.split("the user said:", 1)[-1].strip()
        if said.startswith("The user wants to clarify"):
            return "(declined the questions, to clarify first)"
        return said.split("\n\n")[0] or None
    return None


def read_json(path):
    """A small side file's contents, or None when it is missing or half-written."""
    try:
        return json.loads(path.read_text())
    except (OSError, ValueError):
        return None


class ToolCalls:
    """How many tool calls returned, and how many of them failed."""

    def __init__(self):
        self.total = self.failed = 0

    def count(self, entry):
        content = entry.get("message", {}).get("content")
        if entry.get("type") != "user" or not isinstance(content, list):
            return
        for part in content:
            if isinstance(part, dict) and part.get("type") == "tool_result":
                self.total += 1
                self.failed += bool(part.get("is_error"))


def subagent_counts(session_dir, since):
    """(label, failed, total) for each subagent of a session that made tool calls since then."""
    counts = []
    for path in sorted((session_dir / "subagents").glob("agent-*.jsonl")):
        if path.stat().st_mtime < since.epoch:
            continue
        calls = ToolCalls()
        for entry in entries(path, since):
            calls.count(entry)
        if not calls.total:
            continue
        stem = path.name[: -len(".jsonl")]
        label = stem
        meta = session_dir / "subagents" / (stem + ".meta.json")
        skill = session_dir / "subagents" / (stem + ".forked-skill.json")
        info = read_json(meta)
        if info:
            label = " ".join(filter(None, [info.get("agentType"), info.get("description") and f"({info['description']})"]))
        elif read_json(skill):
            label = "/" + read_json(skill).get("skillName", stem)
        counts.append((label, calls.failed, calls.total))
    return counts


def session(path, since):
    if is_night(path):
        return None
    custom_title = ai_title = None
    messages = []
    calls = ToolCalls()
    asked = set()
    for entry in entries(path, since):
        kind = entry.get("type")
        if kind == "custom-title":
            custom_title = entry.get("customTitle")
        elif kind == "ai-title":
            ai_title = entry.get("aiTitle")
        timestamp = entry.get("timestamp")
        if not timestamp:
            continue
        calls.count(entry)
        if kind == "user":
            who, text = "Maintainer", typed(entry) or answered(entry, asked)
        elif kind == "assistant":
            who, text = "Claude", shown(entry, asked)
        elif kind == "attachment":
            who, text = "Maintainer", queued(entry)
        else:
            continue
        if text:
            messages.append((timestamp, who, text))
    subagents = subagent_counts(path.with_suffix(""), since)
    if not messages and not subagents:
        return None
    first = messages[0][0] if messages else ""
    title = custom_title or ai_title
    header = f"## ~/{path.relative_to(Path.home())}"
    if title:
        header += f": {title}"
    if first:
        last = messages[-1][0]
        same_day = local(first, "%F") == local(last, "%F")
        header += f" ({local(first, '%a %d %b %H:%M')} to {local(last, '%H:%M' if same_day else '%a %d %b %H:%M')})"
    failures = f"Failed tool calls: {calls.failed} of {calls.total}"
    if subagents:
        failing = [f"{label} {f} of {t}" for label, f, t in subagents if f]
        clean = len(subagents) - len(failing)
        rest = [f"{clean} {'more ' if failing else ''}with none"] if clean else []
        failures += "; subagents: " + ", ".join(failing + rest)
    lines = [header, failures]
    lines += [f"\n[{local(timestamp)}] {who}: {text}" for timestamp, who, text in messages]
    return first, "\n".join(lines)


def opens_night(lines):
    """Whether a transcript's lines, up to its first user message, are the night's: a scheduled
    run of the plusplus-night task, or a launchd run titled "Nightly retro" (`claude --name`
    wrote that title as the first line). A session the app starts in a worktree of its own opens
    with a reminder saying so, before the task.

    >>> opens_night(['{"type":"queue-operation"}',
    ...     '{"type":"user","message":{"content":"<scheduled-task name=\\\\"plusplus-night\\\\" file=\\\\"x\\\\">\\\\n/night"}}'])
    True
    >>> opens_night(['{"type":"user","message":{"content":"<system-reminder>\\\\nIn a worktree.</system-reminder>\\\\n\\\\n<scheduled-task name=\\\\"plusplus-night\\\\">"}}'])
    True
    >>> opens_night(['{"type":"custom-title","customTitle":"Nightly retro"}', '{"type":"user","message":{"content":"/retro nightly"}}'])
    True
    >>> opens_night(['{"type":"user","message":{"content":"<scheduled-task name=\\\\"other\\\\">"}}'])
    False
    """
    for line in lines:
        try:
            entry = json.loads(line)
        except ValueError:
            continue
        if not isinstance(entry, dict):
            continue
        if entry.get("type") == "custom-title" and entry.get("customTitle") == RETRO_SESSION_TITLE:
            return True
        if entry.get("type") == "user":
            text = text_parts(entry.get("message", {}).get("content")) or ""
            return REMINDER.sub("", text).lstrip().startswith(NIGHT_TASK)
    return False


def is_night(path):
    with open(path, encoding="utf-8", errors="replace") as lines:
        return opens_night(lines)


def retro_session():
    """The newest night's transcript, in the main checkout's folder or a worktree's, or None."""
    paths = sorted((path for folder in project_folders() for path in folder.glob("*.jsonl")),
                   key=lambda path: path.stat().st_mtime, reverse=True)
    return next((path for path in paths if is_night(path)), None)


def last_reply(path):
    """All the text the assistant showed since the last message it received (a prompt or a
    subagent's hand-back), or since the one before when it has shown nothing since, as (UTC
    timestamp of its last part, text), or None. Claude Code writes each part of a reply as its
    own entry, and its own notices, such as an API error, as synthetic ones, which count here."""
    turn, last = [], None
    for entry in entries(path, Since(datetime.fromtimestamp(0, timezone.utc))):
        message = entry.get("message", {})
        if entry.get("type") == "user" and text_parts(message.get("content")) is not None:
            turn = []  # a message it received, not a tool's result
        elif entry.get("type") == "assistant" and entry.get("timestamp") and not entry.get("isSidechain"):
            synthetic = message.get("model") == "<synthetic>"
            text = text_parts(message.get("content")) if synthetic else shown(entry, set())
            if text:
                turn.append(text.strip())
                last = (entry["timestamp"], turn)
    return last and (last[0], "\n\n".join(last[1]))


def print_retro_reply():
    path = retro_session()
    if path is None:
        print(f"No night's session in {project_folders()[0]} or its worktrees'.", file=sys.stderr)
        sys.exit(1)
    reply = last_reply(path)
    if reply is None:
        print(f"No reply yet in ~/{path.relative_to(Path.home())}.")
        return
    timestamp, text = reply
    print(f"Last reply, {local(timestamp, '%a %d %b %H:%M')}:\n\n{text}")


def last_run(argv):
    """Prints the main checkout's .build/retro/last-run, or with a time writes it. A Python write,
    since a session the app starts in a worktree of its own may not Write in the main checkout."""
    path = main_checkout() / ".build/retro/last-run"
    if argv:
        parse_since(argv[0])
        path.parent.mkdir(parents=True, exist_ok=True)
        path.write_text(argv[0].strip() + "\n")
    elif path.exists():
        print(path.read_text().strip())


def whole_sessions(sized):
    """Of (path, size) pairs, each session's one transcript. A session that moves to another
    worktree is copied whole into that worktree's folder under the same file name and carries on
    there, its subagents with it, so the biggest copy holds all of the others.

    >>> whole_sessions([("a/1.jsonl", 5), ("b/1.jsonl", 9), ("a/2.jsonl", 3), ("c/1.jsonl", 5)])
    ['b/1.jsonl', 'a/2.jsonl']
    """
    biggest = {}
    for path, size in sized:
        name = str(path).rsplit("/", 1)[-1]
        if name not in biggest or size > biggest[name][1]:
            biggest[name] = (path, size)
    return [path for path, _ in biggest.values()]


def main():
    if sys.argv[1:] == ["--retro-reply"]:
        print_retro_reply()
        return
    if sys.argv[1:2] == ["--last-run"] and len(sys.argv) <= 3:
        last_run(sys.argv[2:])
        return
    if len(sys.argv) not in (2, 3) or sys.argv[1].startswith("-"):
        usage()
    since = Since(parse_since(sys.argv[1]))
    found = []
    sized = []
    checkout = main_checkout()
    folders = [(folder, False) for folder in project_folders()] + [(folder, True) for folder in parent_folders()]
    for folder, must_have_worked_in in folders:
        for path in folder.glob("*.jsonl"):
            status = path.stat()
            if status.st_mtime < since.epoch or (must_have_worked_in and not worked_in(path, checkout)):
                continue
            sized.append((path, status.st_size))
    for path in whole_sessions(sized):
        result = session(path, since)
        if result:
            found.append(result)
    shown_since = since.moment.astimezone().strftime("%a %d %b %H:%M")
    summary = f"# {len(found)} sessions since {shown_since}" if found else f"No sessions since {shown_since}."
    text = "\n\n".join([summary] + [text for _, text in sorted(found)]) + "\n"
    if len(sys.argv) == 3:
        out = Path(sys.argv[2])
        out.parent.mkdir(parents=True, exist_ok=True)
        out.write_text(text, encoding="utf-8")
        print(summary)
    else:
        print(text, end="")


if __name__ == "__main__":
    main()
