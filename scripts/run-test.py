#!/usr/bin/env python3
"""`scripts/run.sh`'s launch arguments, plain and for the stress workout, with `xcrun` and
`xcodebuild` replaced by stand-ins that record each call, in a copy of the scripts: no build, no
simulator.

    python3 scripts/run-test.py
"""
import os
import plistlib
import re
import shlex
import shutil
import subprocess
import tempfile
import unittest
from pathlib import Path

SCRIPTS = Path(__file__).resolve().parent
ROOT = SCRIPTS.parent
STAND_IN = """#!/bin/bash
printf '%q ' "$(basename "$0")" "$@" >> "$CALLS"
echo >> "$CALLS"
"""
# Reads one key, as `plutil -extract <key> raw -o - <plist>` does.
PLUTIL = """#!/usr/bin/env python3
import plistlib, sys
_, key, _, _, _, path = sys.argv[1:]
print(plistlib.load(open(path, "rb"))[key])
"""


class Arguments(unittest.TestCase):
    def setUp(self):
        self.dir = tempfile.TemporaryDirectory()
        root = Path(self.dir.name)
        (root / "scripts").mkdir()
        for name in ("run.sh", "common.sh", "build.sh", "sim.sh"):
            shutil.copy2(SCRIPTS / name, root / "scripts" / name)
        app = root / ".build/DerivedData/Build/Products/Debug-iphonesimulator/PlusPlus.app"
        app.mkdir(parents=True)
        (app / "Info.plist").write_bytes(plistlib.dumps({"CFBundleIdentifier": "test.bundle"}))
        tools = root / "bin"
        tools.mkdir()
        for name in ("xcrun", "xcodebuild"):
            (tools / name).write_text(STAND_IN)
            (tools / name).chmod(0o755)
        if not shutil.which("plutil"):  # Linux, where "PR check" runs this
            (tools / "plutil").write_text(PLUTIL)
            (tools / "plutil").chmod(0o755)
        # The wait for the first frame, which has none to wait for here.
        (tools / "sleep").write_text("#!/bin/bash\n")
        (tools / "sleep").chmod(0o755)
        self.run_sh = root / "scripts" / "run.sh"
        self.calls = root / "calls"
        self.calls.touch()
        # A simulator other than the checkout's own skips creating and counting simulators.
        self.env = {"PATH": f"{tools}:/usr/bin:/bin", "HOME": os.environ["HOME"],
                    "CALLS": str(self.calls), "PLUSPLUS_SIMULATOR": "Test"}

    def tearDown(self):
        self.dir.cleanup()

    def run_script(self, *args):
        return subprocess.run([str(self.run_sh), *args], env=self.env, capture_output=True,
                              text=True, timeout=60)

    def launch(self, *args):
        """The arguments the app was launched with, after its bundle id; the text sizes set
        before the launch; and the screenshot."""
        result = self.run_script(*args)
        self.assertEqual(result.returncode, 0, result.stderr)
        calls = [shlex.split(line) for line in self.calls.read_text().splitlines()]
        launches = [i for i, call in enumerate(calls) if call[:3] == ["xcrun", "simctl", "launch"]]
        self.assertEqual(len(launches), 1, calls)
        launch = calls[launches[0]]
        self.assertEqual(launch[3:5], ["Test", "test.bundle"])
        sizes = [call[5] for call in calls[:launches[0]]
                 if call[:5] == ["xcrun", "simctl", "ui", "Test", "content_size"]]
        return launch[5:], sizes, result.stdout.strip().splitlines()[-1]

    def test_a_plain_run_launches_with_no_arguments(self):
        arguments, sizes, shot = self.launch("set-logging")
        self.assertEqual(arguments, [])
        self.assertEqual(sizes, [])
        self.assertTrue(shot.endswith("/.build/screenshots/set-logging.png"), shot)

    def test_the_stress_workout_holds_each_case_at_a_large_text_size(self):
        arguments, sizes, shot = self.launch("--stress")
        options = dict(zip(arguments[::2], arguments[1::2]))
        self.assertEqual(len(options) * 2, len(arguments), arguments)
        self.assertEqual(options["-resetStore"], "YES")
        self.assertEqual(options["-seedExercises"],
                         "dumbbell-bench-press,bulgarian-split-squat,romanian-deadlift,side-plank")
        self.assertEqual(options["-seedSuperset"], "0,1")
        self.assertNotIn("-seedWorkout", options)
        self.assertEqual(sizes, ["extra-extra-large"])
        self.assertTrue(shot.endswith("/.build/screenshots/stress.png"), shot)

    def test_started_it_opens_with_no_set_logged(self):
        plain, _, _ = self.launch("--stress")
        self.calls.write_text("")
        started, sizes, shot = self.launch("--stress-started")
        self.assertEqual(started, plain + ["-seedWorkout", "0"])
        self.assertEqual(sizes, ["extra-extra-large"])
        self.assertTrue(shot.endswith("/.build/screenshots/stress-started.png"), shot)
        self.calls.write_text("")
        _, _, shot = self.launch("--stress-started", "first")
        self.assertTrue(shot.endswith("/.build/screenshots/first.png"), shot)

    def test_every_seeded_exercise_is_built_in(self):
        arguments, _, _ = self.launch("--stress")
        ids = arguments[arguments.index("-seedExercises") + 1].split(",")
        sources = "".join(path.read_text() for path in
                          (ROOT / "Packages/Sources/WorkoutStore").glob("BuiltInExercises*.swift"))
        built_in = set(re.findall(r'id: "([^"]+)"', sources))
        self.assertEqual([id for id in ids if id not in built_in], [])

    def test_an_unknown_flag_or_a_stray_argument_prints_usage_and_builds_nothing(self):
        for args in (["--stres"], ["shot", "--stress"], ["--stress", "a", "b"],
                     ["--stress", "--stress-started"]):
            result = self.run_script(*args)
            self.assertEqual(result.returncode, 64, args)
            self.assertIn("scripts/run.sh --stress [name]", result.stderr, args)
            self.assertIn("sim.sh reset", result.stderr, args)
            self.assertNotIn("source", result.stderr, args)
            self.assertEqual(self.calls.read_text(), "", args)


if __name__ == "__main__":
    unittest.main()
