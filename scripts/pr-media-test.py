#!/usr/bin/env python3
"""scripts/pr-media.sh in a scratch clone with a local origin and a stand-in gh: the names its
files get on the pr-media branch, and the links it prints. No network.

    python3 scripts/pr-media-test.py    # scripts/test.sh runs it
"""
import os
import shutil
import struct
import subprocess
import tempfile
import unittest
import zlib
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent


def png():
    """A one-pixel PNG, enough for sips to scale."""
    def chunk(kind, data):
        return struct.pack(">I", len(data)) + kind + data + struct.pack(">I", zlib.crc32(kind + data))
    return (b"\x89PNG\r\n\x1a\n" + chunk(b"IHDR", struct.pack(">IIBBBBB", 1, 1, 8, 2, 0, 0, 0))
            + chunk(b"IDAT", zlib.compress(b"\0\0\0\0")) + chunk(b"IEND", b""))


class PrMedia(unittest.TestCase):
    def setUp(self):
        self.tmp = os.path.realpath(tempfile.mkdtemp())
        self.addCleanup(shutil.rmtree, self.tmp)
        self.clone, self.origin = os.path.join(self.tmp, "clone"), os.path.join(self.tmp, "origin.git")
        fake = os.path.join(self.tmp, "fake")
        os.makedirs(os.path.join(self.clone, "scripts"))
        os.makedirs(fake)
        shutil.copy(ROOT / "scripts" / "pr-media.sh", os.path.join(self.clone, "scripts"))
        Path(fake, "gh").write_text("#!/bin/sh\necho owner/repo\n")
        os.chmod(os.path.join(fake, "gh"), 0o755)
        if not shutil.which("sips"):  # Linux, where "PR check" runs this: the image, unscaled
            Path(fake, "sips").write_text('#!/bin/sh\ncp "$3" "$5"\n')
            os.chmod(os.path.join(fake, "sips"), 0o755)
        self.env = {key: value for key, value in os.environ.items() if not key.startswith("GIT_CONFIG_")}
        self.env.update(PATH=fake + os.pathsep + os.environ["PATH"], GIT_CONFIG_GLOBAL=os.devnull,
                        GIT_CONFIG_NOSYSTEM="1", GIT_AUTHOR_NAME="t", GIT_AUTHOR_EMAIL="t@example.com",
                        GIT_COMMITTER_NAME="t", GIT_COMMITTER_EMAIL="t@example.com")
        for args in (["init", "--quiet", "--bare", self.origin], ["init", "--quiet", self.clone],
                     ["-C", self.clone, "remote", "add", "origin", self.origin]):
            subprocess.run(["git", *args], env=self.env, check=True)

    def files(self, *names):
        paths = []
        for name in names:
            path = Path(self.tmp, "shots", name)
            path.parent.mkdir(parents=True, exist_ok=True)
            path.write_bytes(png())
            paths.append(str(path))
        return paths

    def pr_media(self, *files):
        return subprocess.run([os.path.join(self.clone, "scripts", "pr-media.sh"), "7", *files],
                              env=self.env, capture_output=True, text=True, timeout=60)

    def on_branch(self):
        listed = subprocess.run(["git", "-C", self.origin, "ls-tree", "-r", "--name-only", "pr-media"],
                                env=self.env, capture_output=True, text=True)
        return listed.stdout.split()

    def test_two_files_that_would_share_a_name_are_refused_and_nothing_is_pushed(self):
        before, after = self.files("before/App.png", "after/app.png")
        result = self.pr_media(before, after)
        self.assertEqual(result.returncode, 65, result.stderr)
        self.assertIn(f"{after} and {before} would both be 7/app.png", result.stderr)
        self.assertEqual(self.on_branch(), [])

    def test_a_name_s_spaces_and_brackets_become_hyphens_and_the_first_push_makes_the_branch(self):
        result = self.pr_media(*self.files("my shot (dark).png"))
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertEqual(result.stdout, "![my-shot--dark-](https://raw.githubusercontent.com/"
                                        "owner/repo/pr-media/7/my-shot--dark-.png)\n")
        self.assertEqual(self.on_branch(), ["7/my-shot--dark-.png"])


if __name__ == "__main__":
    unittest.main()
