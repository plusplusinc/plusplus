#!/usr/bin/env python3
"""`.claude/hooks/pre-push`, given the lines git gives it on stdin: who is reminded, of what, and
that no push is ever refused. Nothing is pushed.

    python3 scripts/pre-push-test.py    # scripts/test.sh runs it
"""
import os
import subprocess
import unittest
from pathlib import Path

HOOK = Path(__file__).resolve().parent.parent / ".claude" / "hooks" / "pre-push"
SHA, NEW = "a" * 40, "0" * 40


def push(ref="refs/heads/topic", sha=SHA, remote=NEW, **session):
    """What the hook prints for a push of `sha` to `ref`, which is at `remote` on GitHub."""
    env = {key: value for key, value in os.environ.items()
           if key not in ("CLAUDECODE", "CLAUDE_CODE_REMOTE")}
    result = subprocess.run([str(HOOK), "origin", "url"], input=f"refs/heads/topic {sha} {ref} {remote}\n",
                            env=env | session, capture_output=True, text=True, timeout=30)
    assert result.returncode == 0, f"the push was refused: {result.stderr}"
    return result.stderr


class PrePush(unittest.TestCase):
    def test_an_agents_push_names_the_steps_owed_and_the_check_to_watch(self):
        for remote in (NEW, "b" * 40):  # a branch's first push, and a later one
            with self.subTest(remote=remote):
                printed = push(remote=remote, CLAUDECODE="1")
                for step in ("/simplify", "/code-review", "scripts/lint.sh", "scripts/test.sh", "simulator tests"):
                    self.assertIn(step, printed)
                self.assertIn(f"--commit {SHA}", printed)
                self.assertIn("gh pr checks topic --watch", printed)

    def test_a_push_with_no_pr_to_watch_prints_nothing(self):
        for name, printed in {
            "a person's": push(),
            "a cloud session's": push(CLAUDECODE="1", CLAUDE_CODE_REMOTE="true"),
            "a tag": push(ref="refs/tags/v1", CLAUDECODE="1"),
            "a PR's pictures": push(ref="refs/heads/pr-media", CLAUDECODE="1"),
            "a deletion": push(sha=NEW, remote=SHA, CLAUDECODE="1"),
        }.items():
            with self.subTest(name):
                self.assertEqual(printed, "")


if __name__ == "__main__":
    unittest.main()
