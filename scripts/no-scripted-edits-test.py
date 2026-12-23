#!/usr/bin/env python3
"""`.claude/hooks/no-scripted-edits.py`, given a Bash call's JSON as Claude Code gives it: which
commands it refuses and which it lets go.

    python3 scripts/no-scripted-edits-test.py

No command here is run, only read by the hook.
"""
import json
import subprocess
import sys
import tempfile
import unittest
from pathlib import Path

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
    "sed that only prints": "sed -n '1,20p' CLAUDE.md",
    "sed told about -i in a pattern": "grep -rn 'sed -i' CLAUDE.md",
    "git's own": "git checkout origin/main -- CLAUDE.md && git mv README.md docs/README.md",
    "the formatter": "scripts/lint.sh --fix CLAUDE.md",
    "Python that reads": "python3 -c \"print(open('CLAUDE.md').read())\"",
    "Python that reads one file and writes elsewhere":
        "python3 - <<'EOF'\ntext = open('CLAUDE.md').read()\nopen('.slices/copy.md', 'w').write(text)\n"
        "EOF",
    "a script with a heredoc of its own": "python3 scripts/board.py <<'EOF'\nopen('CLAUDE.md', 'w')\n"
                                          "EOF",
    "Python that doesn't parse": "python3 -c \"open('CLAUDE.md', 'w'\"",
    "nothing": "",
}


def hook(command, folder=ROOT):
    call = {"tool_name": "Bash", "tool_input": {"command": command}, "cwd": str(folder)}
    return subprocess.run([sys.executable, "-I", str(HOOK)], input=json.dumps(call),
                          capture_output=True, text=True, timeout=30)


class Decisions(unittest.TestCase):
    def test_a_scripted_edit_is_refused_and_told_to_use_edit(self):
        for name, command in REFUSED.items():
            with self.subTest(name):
                result = hook(command)
                self.assertEqual(result.returncode, 2, result.stderr)
                self.assertIn("Make the change with Edit", result.stderr)

    def test_everything_else_goes_through_silently(self):
        for name, command in ALLOWED.items():
            with self.subTest(name):
                result = hook(command)
                self.assertEqual((result.returncode, result.stderr), (0, ""))

    def test_another_repository_is_not_its_business(self):
        with tempfile.TemporaryDirectory() as folder:
            subprocess.run(["git", "init", "-q", folder], check=True)
            self.assertEqual(hook("echo hello > note.md", folder).returncode, 0)


if __name__ == "__main__":
    unittest.main()
