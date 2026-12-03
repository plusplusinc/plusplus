#!/usr/bin/env python3
"""`ci_scripts/tag-version.sh`'s reading of Xcode Cloud's CI_TAG: a release tag's version is
written for the build, no tag writes nothing, and any other tag fails.

    python3 scripts/tag-version-test.py
"""
import shutil
import subprocess
import tempfile
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
TAG_VERSION = ROOT / "ci_scripts" / "tag-version.sh"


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
        for tag in ("v0.3", "0.3.0", "v0.3.0-beta", "vnext", "release-0.3.0", "v01.2.3",
                    "v0.07.0", "v0.3.0\nX = 1"):
            result = self.run_with(tag)
            self.assertEqual(result.returncode, 1, tag)
            self.assertIn("is not vX.Y.Z", result.stderr, tag)
            self.assertFalse(self.out.exists(), tag)


class Wiring(unittest.TestCase):
    """The build reads what the script writes; `#include?` would hide a miss, and the tagged
    build would ship as Base.xcconfig's version."""

    def test_the_script_writes_by_default_the_file_base_includes(self):
        with tempfile.TemporaryDirectory() as root:
            (Path(root) / "ci_scripts").mkdir()
            (Path(root) / "Config").mkdir()
            shutil.copy(TAG_VERSION, Path(root) / "ci_scripts")
            result = subprocess.run([str(Path(root) / "ci_scripts" / TAG_VERSION.name)],
                                    env={"PATH": "/usr/bin:/bin", "CI_TAG": "v1.2.3"},
                                    capture_output=True, text=True, timeout=10)
            self.assertEqual(result.returncode, 0, result.stderr)
            written = (Path(root) / "Config" / "TagVersion.xcconfig").read_text()
            self.assertEqual(written, "MARKETING_VERSION = 1.2.3\n")

    def test_base_includes_it_after_its_own_version(self):
        lines = (ROOT / "Config" / "Base.xcconfig").read_text().splitlines()
        own = next(i for i, line in enumerate(lines) if line.startswith("MARKETING_VERSION ="))
        self.assertIn('#include? "TagVersion.xcconfig"', lines[own + 1:])

    def test_post_clone_runs_it(self):
        post_clone = (ROOT / "ci_scripts" / "ci_post_clone.sh").read_text().splitlines()
        self.assertIn("ci_scripts/tag-version.sh", post_clone)


if __name__ == "__main__":
    unittest.main()
