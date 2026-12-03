#!/usr/bin/env python3
"""`ci_scripts/tag-version.sh`'s reading of Xcode Cloud's CI_TAG: a release tag's version is
written for the build, no tag writes nothing, and any other tag fails.

    python3 scripts/tag-version-test.py
"""
import os
import subprocess
import tempfile
import unittest
from pathlib import Path

TAG_VERSION = Path(__file__).resolve().parent.parent / "ci_scripts" / "tag-version.sh"


class TagVersion(unittest.TestCase):
    def setUp(self):
        self.dir = tempfile.TemporaryDirectory()
        self.out = Path(self.dir.name) / "TagVersion.xcconfig"

    def tearDown(self):
        self.dir.cleanup()

    def run_with(self, tag):
        env = {"PATH": "/usr/bin:/bin"}
        if tag is not None:
            env["CI_TAG"] = tag
        return subprocess.run([str(TAG_VERSION), str(self.out)], env=env, capture_output=True,
                              text=True, timeout=10)

    def test_a_release_tag_writes_its_version(self):
        for tag, version in (("v0.3.0", "0.3.0"), ("v1.12.104", "1.12.104")):
            result = self.run_with(tag)
            self.assertEqual(result.returncode, 0, result.stderr)
            self.assertEqual(self.out.read_text(), f"MARKETING_VERSION = {version}\n", tag)

    def test_no_tag_writes_nothing(self):
        for tag in (None, ""):
            result = self.run_with(tag)
            self.assertEqual(result.returncode, 0, result.stderr)
            self.assertFalse(self.out.exists(), repr(tag))

    def test_a_tag_of_another_form_fails_and_writes_nothing(self):
        for tag in ("v0.3", "0.3.0", "v0.3.0-beta", "vnext", "release-0.3.0", "v0.3.0\nX = 1"):
            result = self.run_with(tag)
            self.assertEqual(result.returncode, 1, tag)
            self.assertIn("is not vX.Y.Z", result.stderr, tag)
            self.assertFalse(self.out.exists(), tag)


if __name__ == "__main__":
    unittest.main()
