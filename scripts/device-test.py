#!/usr/bin/env python3
"""`scripts/device.sh`'s arguments, and its turn to a link when no iPhone is in reach, with
`xcrun` and `xcodebuild` replaced by stand-ins that record each call: no build, no phone, no
network.

    python3 scripts/device-test.py
"""
import json
import os
import shutil
import subprocess
import tempfile
import unittest
from pathlib import Path

DEVICE = Path(__file__).resolve().with_name("device.sh")
STAND_IN = """#!/bin/bash
echo "$(basename "$0") $*" >> "$CALLS"
case "$(basename "$0") $*" in
    "xcrun devicectl list devices"*) echo "${DEVICES:-$NO_DEVICES}" ;;
    *) exit 1 ;;
esac
"""


def device(kind, udid, name, transport):
    return {"properties": {
        "hardware": {"deviceType": kind, "udid": udid, "reality": "physical"},
        "connection": {"pairingState": "paired", "transportType": transport,
                       "state": "connected"},
        "state": {"name": name},
    }}


PHONE_AND_WATCH = json.dumps({"result": {"devices": [
    device("iPhone", "PHONE-1", "Test iPhone", "wired"),
    device("appleWatch", "WATCH-1", "Test Watch", None),
]}})


class StandIns(unittest.TestCase):
    device = DEVICE

    def setUp(self):
        self.dir = tempfile.TemporaryDirectory()
        self.calls = Path(self.dir.name) / "calls"
        self.calls.touch()
        tools = Path(self.dir.name) / "bin"
        tools.mkdir()
        for name in ("xcrun", "xcodebuild"):
            (tools / name).write_text(STAND_IN)
            (tools / name).chmod(0o755)
        # No wrangler on this PATH, so a run that reaches the link stops before it archives.
        self.env = {"PATH": f"{tools}:/usr/bin:/bin", "HOME": os.environ["HOME"],
                    "CALLS": str(self.calls), "PLUSPLUS_OLDER_SCHEMA": "1",
                    "NO_DEVICES": '{"result": {"devices": []}}',
                    "PLUSPLUS_BUILDS_WORKER": "builds", "PLUSPLUS_BUILDS_HOST": "builds.example"}

    def tearDown(self):
        self.dir.cleanup()

    def run_device(self, *args):
        return subprocess.run([str(self.device), *args], env=self.env, capture_output=True,
                              text=True, timeout=60)


class Arguments(StandIns):
    def test_an_unknown_argument_prints_usage_and_builds_nothing(self):
        for argument in ("--link", "--bogus"):
            result = self.run_device(argument)
            self.assertEqual(result.returncode, 64, argument)
            self.assertEqual(result.stdout, "", argument)
            self.assertIn("usage: scripts/device.sh [--list | --schema]", result.stderr, argument)
            # What to do next: run it bare, since the link needs no flag.
            self.assertIn("makes an install link itself when no iPhone is in reach", result.stderr,
                          argument)
            self.assertEqual(self.calls.read_text(), "", argument)

    def test_the_list_holds_the_phone_in_reach_and_never_its_watch(self):
        self.env["DEVICES"] = PHONE_AND_WATCH
        result = self.run_device("--list")
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertEqual(result.stdout, "PHONE-1\tTest iPhone\n")

    def test_with_no_iphone_in_reach_it_turns_to_a_link_unasked(self):
        result = self.run_device()
        self.assertIn("no iPhone available, so making an install link", result.stdout)
        self.assertEqual(result.returncode, 69, result.stderr)
        self.assertIn("wrangler is not installed", result.stderr)
        self.assertNotIn("xcodebuild", self.calls.read_text())


MODEL = """import SwiftData

/// The newest shape.
enum StoreSchemaV2: VersionedSchema {
    static let versionIdentifier = Schema.Version(2, 0, 0)

    @Model
    final class StoredThing {
        var name = ""
    }
}
"""


class ScratchRepository(StandIns):
    """Runs a copy of the scripts in a repository whose store declares versions 1 and 2, so a
    build leaves this checkout's results alone."""

    def setUp(self):
        super().setUp()
        root = Path(self.dir.name) / "repo"
        (root / "scripts").mkdir(parents=True)
        for name in ("device.sh", "common.sh"):
            shutil.copy2(DEVICE.parent / name, root / "scripts" / name)
        subprocess.run(["git", "init", "-q", str(root)], check=True)
        self.store = root / "Packages/Sources/WorkoutStore"
        self.store.mkdir(parents=True)
        (self.store / "StoreSchemaV1.swift").write_text(
            "enum StoreSchemaV1 { static let v = Schema.Version(1, 0, 0) }\n")
        (self.store / "StoreSchemaV2.swift").write_text(MODEL)
        self.device = root / "scripts/device.sh"
        self.record = root / ".build/phone-schema"


class Build(ScratchRepository):
    def test_with_an_iphone_in_reach_it_builds_for_an_iphone_and_no_simulator(self):
        self.env["DEVICES"] = PHONE_AND_WATCH
        # No signing key there, so none is read.
        self.env["HOME"] = self.dir.name
        self.run_device()
        builds = [c for c in self.calls.read_text().splitlines() if c.startswith("xcodebuild ")]
        self.assertEqual(len(builds), 1, builds)
        self.assertIn(" -destination generic/platform=iOS ", builds[0])


class SchemaGuard(ScratchRepository):
    """The guard against a build that can't read the phone's store."""

    def setUp(self):
        super().setUp()
        del self.env["PLUSPLUS_OLDER_SCHEMA"]

    def record_this_build(self):
        versions = self.run_device("--schema").stdout.split()
        self.assertEqual([v.split("=")[0] for v in versions], ["1.0.0", "2.0.0"])
        self.record.parent.mkdir(exist_ok=True)
        self.record.write_text(f"2.0.0\tother-branch\t{','.join(versions)}\n")

    def change_the_model(self):
        (self.store / "StoreSchemaV2.swift").write_text(
            MODEL.replace('var name = ""', 'var name = ""\n        var note: String?'))

    def assert_refused(self, result, reason):
        self.assertEqual(result.returncode, 65, result.stderr)
        self.assertIn(reason, result.stderr)
        self.assertEqual(self.calls.read_text(), "")

    def assert_passed(self, result):
        self.assertIn("no iPhone available", result.stdout, result.stderr)

    def test_the_same_version_with_another_model_is_refused(self):
        self.record_this_build()
        self.change_the_model()
        self.assert_refused(self.run_device(),
                            "lacks its 2.0.0 or declares another model under that number")
        self.env["PLUSPLUS_OLDER_SCHEMA"] = "1"
        self.assert_passed(self.run_device())

    def test_a_newer_version_over_another_model_of_the_phones_is_refused(self):
        self.record_this_build()
        self.change_the_model()
        (self.store / "StoreSchemaV3.swift").write_text(
            "enum StoreSchemaV3 { static let v = Schema.Version(3, 0, 0) }\n")
        self.assert_refused(self.run_device(), "lacks its 2.0.0")

    def test_the_same_model_passes_whatever_its_comments_and_extensions(self):
        self.record_this_build()
        (self.store / "StoreSchemaV2.swift").write_text(
            MODEL.replace("    @Model", "\n    // Why it is shaped so.\n    @Model")
            + "\nextension StoreSchemaV2.StoredThing {\n    var shown: String { name }\n}\n")
        self.assert_passed(self.run_device())

    def test_a_record_without_models_is_checked_by_its_version_alone(self):
        self.record.parent.mkdir()
        self.record.write_text("2.0.0\tmain\n")
        self.assert_passed(self.run_device())
        self.record.write_text("3.0.0\tmain\n")
        self.calls.write_text("")
        self.assert_refused(self.run_device(), "has schema 3.0.0 from main, and this build lacks")

if __name__ == "__main__":
    unittest.main()
