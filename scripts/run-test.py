#!/usr/bin/env python3
"""`scripts/run.sh`'s launch arguments, plain and for the stress workout, and its checks of the
running app and the screenshot, in a copy of the scripts with `xcrun` and `xcodebuild` replaced by
stand-ins that record each call, and `ps` and `sips` by ones that answer for them; and
`scripts/sim.sh compare` and `subagent-stop` in a temporary clone: no build, no simulator.

    python3 scripts/run-test.py
"""
import json
import os
import plistlib
import re
import shlex
import shutil
import struct
import subprocess
import tempfile
import unittest
from pathlib import Path

SCRIPTS = Path(__file__).resolve().parent
ROOT = SCRIPTS.parent
STAND_IN = """#!/bin/bash
printf '%q ' "$(basename "$0")" "$@" >> "$CALLS"
echo >> "$CALLS"
echo "${PLUSPLUS_SIM_WAIT_SECONDS:-}" > "$CALLS.wait"
[ "${3:-}" != devices ] || echo '{"devices": {"ios": [{"name": "Test", "udid": "Test", "state": "Booted"}]}}'
case "${2:-}" in
    launch)
        echo "test.bundle: 4242"
        [ -n "${LOSES_ARGUMENTS:-}" ] && set -- "${@:1:4}"
        [ -n "${QUITS:-}" ] || echo "/x/PlusPlus.app/PlusPlus${5+ ${*:5}}" > "$CALLS.4242"
        ;;
    io) cp "$PICTURE" "${!#}" ;;
esac
"""
# The process `launch` above started, as `ps -ww -o args= -p <pid>` prints it, or a failure. Outside
# a UTF-8 locale the real one escapes what isn't ASCII.
PS = """#!/bin/bash
[[ "${LC_ALL:-}" == *.UTF-8 ]] || { LC_ALL=C tr '\\200-\\377' '?' < "$CALLS.${!#}"; exit; }
cat "$CALLS.${!#}" 2> /dev/null
"""
# `sips -s format bmp <png> --out <bitmap>`: the pictures here are bitmaps already.
SIPS = """#!/bin/bash
cp "$4" "$6"
"""
# Reads one key, as `plutil -extract <key> raw -o - <plist>` does.
PLUTIL = """#!/usr/bin/env python3
import plistlib, sys
_, key, _, _, _, path = sys.argv[1:]
print(plistlib.load(open(path, "rb"))[key])
"""


BLACK, WHITE, GRAY = (0, 0, 0), (255, 255, 255), (120, 120, 120)
STATUS_BAR = (40, 20, 340, 40, WHITE)
SPINNER = (186, 420, 216, 450, GRAY)


def picture(path, background, *boxes):
    """A bitmap the shape of an iPhone 17's screen, a point a pixel, with (left, top, right,
    bottom, color) boxes on it, laid out as sips does."""
    width, height = 402, 874
    body = bytearray(bytes([*background, 255]) * width * height)
    for left, top, right, bottom, color in boxes:
        for y in range(top, bottom):
            row = y * width
            body[(row + left) * 4:(row + right) * 4] = bytes([*color, 255]) * (right - left)
    path.write_bytes(b"BM" + struct.pack("<IIIIiiHH24x", 54 + len(body), 0, 54, 40, width,
                                         -height, 1, 32) + body)


class Arguments(unittest.TestCase):
    def setUp(self):
        self.dir = tempfile.TemporaryDirectory()
        root = Path(self.dir.name)
        (root / "scripts").mkdir()
        subprocess.run(["git", "init", "--quiet", str(root)], check=True)
        for name in ("run.sh", "common.sh", "build.sh", "sim.sh", "shared-simulators.py", "build-slots.py"):
            shutil.copy2(SCRIPTS / name, root / "scripts" / name)
        app = root / ".build/DerivedData/Build/Products/Debug-iphonesimulator/PlusPlus.app"
        app.mkdir(parents=True)
        (app / "Info.plist").write_bytes(plistlib.dumps({"CFBundleIdentifier": "test.bundle"}))
        tools = root / "bin"
        tools.mkdir()
        stand_ins = {"xcrun": STAND_IN, "xcodebuild": STAND_IN, "ps": PS, "sips": SIPS}
        for name, text in stand_ins.items():
            (tools / name).write_text(text)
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
        # An app that passes, on Void's black: the status bar, a title, and the + in the corner.
        self.picture = root / "picture"
        picture(self.picture, BLACK, STATUS_BAR, (20, 70, 150, 100, WHITE),
                (330, 780, 380, 830, GRAY))
        # A person's simulator is never borrowed, so nothing is created or waited for.
        self.env = {"PATH": f"{tools}:/usr/bin:/bin", "HOME": os.environ["HOME"],
                    "CALLS": str(self.calls), "PLUSPLUS_SIMULATOR": "Test",
                    "PICTURE": str(self.picture)}

    def tearDown(self):
        self.dir.cleanup()

    def run_script(self, *args, **env):
        return subprocess.run([str(self.run_sh), *args], env={**self.env, **env},
                              capture_output=True, text=True, timeout=60)

    def launch(self, *args):
        """The arguments the app was launched with, after its bundle id; the text sizes set
        before the launch; and the screenshot."""
        result = self.run_script(*args)
        self.assertEqual(result.returncode, 0, result.stderr)
        calls = [shlex.split(line) for line in self.calls.read_text().splitlines()]
        launches = [i for i, call in enumerate(calls) if call[:3] == ["xcrun", "simctl", "launch"]]
        launch = calls[launches[-1]]
        if len(launch) > 5:
            # A plain launch and a terminate first, so an open the system has waiting can't start
            # the app between them and the launch, which would then drop its arguments.
            before = calls[launches[-1] - 2:launches[-1]]
            self.assertEqual([call[2:] for call in before],
                             [["launch", "Test", "test.bundle"], ["terminate", "Test", "test.bundle"]])
            launches.pop(0)
        self.assertEqual(len(launches), 1, calls)
        self.assertEqual(launch[3:5], ["Test", "test.bundle"])
        sizes = [call[5] for call in calls[:launches[0]]
                 if call[:5] == ["xcrun", "simctl", "ui", "Test", "content_size"]]
        return launch[5:], sizes, result.stdout.strip().splitlines()[-1]

    def test_a_plain_run_launches_with_no_arguments(self):
        arguments, sizes, shot = self.launch("set-logging")
        self.assertEqual(arguments, [])
        self.assertEqual(sizes, [])
        self.assertTrue(shot.endswith("/.build/screenshots/set-logging.png"), shot)

    def test_what_follows_the_name_reaches_the_app_as_launch_arguments(self):
        seeds = ["-resetStore", "YES", "-seedName", "Push day", "-seedLiveWorkout", "2"]
        arguments, sizes, shot = self.launch("seeded", *seeds)
        self.assertEqual(arguments, seeds)
        self.assertEqual(sizes, [])
        self.assertTrue(shot.endswith("/.build/screenshots/seeded.png"), shot)

    def test_the_stress_workout_holds_each_case_at_a_large_text_size(self):
        arguments, sizes, shot = self.launch("--stress")
        options = dict(zip(arguments[::2], arguments[1::2]))
        self.assertEqual(len(options) * 2, len(arguments), arguments)
        self.assertEqual(options["-resetStore"], "YES")
        self.assertEqual(options["-seedExercises"],
                         "dumbbell-bench-press,bulgarian-split-squat,romanian-deadlift,side-plank")
        self.assertEqual(options["-seedSuperset"], "0,1")
        self.assertEqual(options["-seedTime"], "1100")
        self.assertNotIn("-seedLiveWorkout", options)
        self.assertEqual(sizes, ["extra-large"])
        self.assertTrue(shot.endswith("/.build/screenshots/stress.png"), shot)

    def test_started_it_opens_with_no_set_logged(self):
        plain, _, _ = self.launch("--stress")
        self.calls.write_text("")
        started, sizes, shot = self.launch("--stress-started")
        self.assertEqual(started, plain + ["-seedLiveWorkout", "0"])
        self.assertEqual(sizes, ["extra-large"])
        self.assertTrue(shot.endswith("/.build/screenshots/stress-started.png"), shot)
        self.calls.write_text("")
        _, _, shot = self.launch("--stress-started", "first")
        self.assertTrue(shot.endswith("/.build/screenshots/first.png"), shot)

    def test_soon_shortens_the_wait_for_a_simulator_and_changes_nothing_else(self):
        plain, _, _ = self.launch("--stress")
        self.assertEqual(Path(f"{self.calls}.wait").read_text(), "\n")
        self.calls.write_text("")
        soon, sizes, shot = self.launch("--soon", "--stress", "first")
        self.assertEqual(Path(f"{self.calls}.wait").read_text(), "30\n")
        self.assertEqual(soon, plain)
        self.assertEqual(sizes, ["extra-large"])
        self.assertTrue(shot.endswith("/.build/screenshots/first.png"), shot)

    def test_with_no_build_slot_free_it_says_so_past_the_build_log_and_builds_nothing(self):
        self.env.update(PLUSPLUS_MAX_BUILDS="0", PLUSPLUS_BUILD_WAIT_SECONDS="0.1")
        result = self.run_script()
        self.assertEqual(result.returncode, 75)
        self.assertIn("waiting for a build slot", result.stderr)
        self.assertIn("so nothing ran", result.stderr)
        self.assertNotIn("xcodebuild", self.calls.read_text())

    def test_every_seeded_exercise_is_built_in(self):
        arguments, _, _ = self.launch("--stress")
        ids = arguments[arguments.index("-seedExercises") + 1].split(",")
        sources = "".join(path.read_text() for path in
                          (ROOT / "Packages/Sources/WorkoutRules").glob("BuiltInExercises*.swift"))
        built_in = set(re.findall(r'id: "([^"]+)"', sources))
        self.assertEqual([id for id in ids if id not in built_in], [])

    def fails(self, why, *args, **env):
        result = self.run_script(*args, **env)
        self.assertEqual(result.returncode, 1, result.stderr)
        self.assertIn(why, result.stderr.strip().splitlines()[-1])
        # The last line is what an agent Reads.
        self.assertNotIn(".png", result.stdout.strip().splitlines()[-1])

    def test_an_app_running_without_its_arguments_fails(self):
        self.fails("isn't running with the arguments", "--stress", LOSES_ARGUMENTS="1")

    def test_an_argument_with_an_accent_passes_from_a_shell_with_no_locale(self):
        result = self.run_script("seeded", "-seedName", "Séance – push")
        self.assertEqual(result.returncode, 0, result.stderr)

    def test_an_app_that_quit_fails(self):
        self.fails("process 4242 is: gone", QUITS="1")

    def test_a_screen_with_no_app_on_it_fails(self):
        screens = {"black": (BLACK,),
                   "a spinner under the status bar": (BLACK, STATUS_BAR, SPINNER)}
        for name, screen in screens.items():
            with self.subTest(name):
                picture(self.picture, *screen)
                self.fails("blank or only a spinner")

    def test_a_picture_that_cannot_be_read_fails(self):
        self.picture.write_text("not a picture")
        self.fails("could not read")

    def test_an_unknown_flag_or_a_stray_argument_prints_usage_and_builds_nothing(self):
        for args in (["--stres"], ["shot", "--stress"], ["--stress", "a", "b"],
                     ["--stress", "--stress-started"], ["--stress", "--soon"],
                     ["-seedName", "Push", "shot"], ["shot", "other"],
                     ["shot", "-seedName", "Push", "--stress"]):
            result = self.run_script(*args)
            self.assertEqual(result.returncode, 64, args)
            self.assertIn("scripts/run.sh --stress [name]", result.stderr, args)
            self.assertIn("sim.sh reset", result.stderr, args)
            self.assertNotIn("source", result.stderr, args)
            self.assertEqual(self.calls.read_text(), "", args)


# A `swift` whose package doesn't compile: `swift test --quiet` says only that the build failed,
# and `swift build` names the error, in color, twice.
FAKE_SWIFT = """#!/bin/bash
printf '%s ' "$@" >> "$CALLS"
echo >> "$CALLS"
if [ "$1" = test ]; then
    echo "error: Build failed"
    echo "error: fatalError"
else
    echo "Building for debugging..."
    printf '/p/Tests/T.swift:3:31: \\033[1;31merror: \\033[1;39mcannot find %s in scope\\033[0;0m\\n' UUID UUID
    echo "error: Build failed"
fi
exit 1
"""


class FastTests(unittest.TestCase):
    def test_a_package_that_does_not_compile_fails_naming_the_compilers_errors(self):
        with tempfile.TemporaryDirectory() as folder:
            root = Path(folder)
            (root / "scripts").mkdir()
            (root / "bin").mkdir()
            for name in ("test.sh", "common.sh", "xcresult.py"):
                shutil.copy2(SCRIPTS / name, root / "scripts" / name)
            (root / "bin/swift").write_text(FAKE_SWIFT)
            (root / "bin/swift").chmod(0o755)
            calls = root / "calls"
            result = subprocess.run(
                [str(root / "scripts/test.sh")], capture_output=True, text=True, timeout=60,
                env={"PATH": f"{root / 'bin'}:/usr/bin:/bin", "HOME": os.environ["HOME"],
                     "CALLS": str(calls), "PLUSPLUS_NO_BUILD_SLOT": "1"})
            self.assertNotEqual(result.returncode, 0)
            self.assertEqual(
                result.stdout.count("/p/Tests/T.swift:3:31: error: cannot find UUID in scope\n"), 1,
                result.stdout + result.stderr)
            self.assertTrue(result.stdout.strip().splitlines()[-1].startswith("tests FAILED (fast)"))
            self.assertEqual([line.split()[0] for line in calls.read_text().splitlines()],
                             ["test", "build"])


# What a UI test file that checks the largest text size has in it: the accessibility audit, or a
# launch at that size.
CHECKS_LARGEST_TEXT = re.compile(r"\bperformAccessibilityAudit\(|\blargestTextSize\b|AccessibilityXXXL")


class SimulatorFilters(unittest.TestCase):
    def largest_text_classes(self):
        """The UI test classes with a file, an extension's included, that checks that size."""
        classes = set()
        for path in (ROOT / "PlusPlusUITests").glob("*.swift"):
            text = path.read_text()
            if CHECKS_LARGEST_TEXT.search(text):
                named = re.findall(r"^(?:[\w@]+ )*(?:class|extension) (\w+UITests)\b", text, re.M)
                self.assertTrue(named, f"{path.name} checks the largest text size outside a UI test "
                                       "class, so this can't tell which classes run it")
                classes.update(named)
        return classes

    def test_largest_text_runs_every_class_that_checks_it_beside_the_other_filters(self):
        with tempfile.TemporaryDirectory() as folder:
            root = Path(folder)
            (root / "scripts").mkdir()
            (root / "bin").mkdir()
            for name in ("test.sh", "common.sh", "xcresult.py", "build-slots.py"):
                shutil.copy2(SCRIPTS / name, root / "scripts" / name)
            # Records the build's arguments and fails it, so no simulator is looked for.
            (root / "bin/xcodebuild").write_text('#!/bin/bash\nprintf "%s\\n" "$@" > "$CALLS"\nexit 1\n')
            (root / "bin/xcodebuild").chmod(0o755)
            calls = root / "calls"
            result = subprocess.run(
                [str(root / "scripts/test.sh"), "sim", "SessionTests", "largest-text"],
                capture_output=True, text=True, timeout=60,
                env={"PATH": f"{root / 'bin'}:/usr/bin:/bin", "HOME": os.environ["HOME"],
                     "CALLS": str(calls), "PLUSPLUS_NO_BUILD_SLOT": "1", "PLUSPLUS_SIMULATOR": "Test"})
            self.assertTrue(calls.exists(), result.stdout + result.stderr)
            ran = [line for line in calls.read_text().splitlines() if line.startswith("-only-testing:")]
            self.assertEqual(
                sorted(ran),
                sorted(["-only-testing:SessionTests"]
                       + [f"-only-testing:PlusPlusUITests/{name}" for name in self.largest_text_classes()]),
                "LARGEST_TEXT in scripts/test.sh is out of step with the UI tests")


# A run.sh stand-in for `scripts/sim.sh compare`: writes a screenshot saying which commit made it
# and prints its path last, as run.sh does.
FAKE_RUN = """#!/bin/bash
[ -z "${FAIL_ON:-}" ] || ! grep -q "$FAIL_ON" scripts/run.sh || exit 1
mkdir -p .build/screenshots
echo "building"
echo %s > ".build/screenshots/${1:-app}.png"
echo "$PWD/.build/screenshots/${1:-app}.png"
"""
GIT_ENV = {"GIT_AUTHOR_NAME": "t", "GIT_AUTHOR_EMAIL": "t@example.com",
           "GIT_COMMITTER_NAME": "t", "GIT_COMMITTER_EMAIL": "t@example.com"}


class Checkout(unittest.TestCase):
    """`scripts/sim.sh compare` and `subagent-stop`, in a clone of a temporary origin whose main
    and branch each carry the simulator scripts and a run.sh stand-in: no build, no simulator."""

    def setUp(self):
        self.dir = tempfile.TemporaryDirectory()
        top = Path(self.dir.name).resolve()
        self.repo = top / "work"
        subprocess.run(["git", "init", "-q", "--bare", "-b", "main", str(top / "origin.git")],
                       check=True)
        subprocess.run(["git", "clone", "-q", str(top / "origin.git"), str(self.repo)], check=True,
                       capture_output=True)
        (self.repo / "scripts").mkdir()
        for name in ("common.sh", "sim.sh", "shared-simulators.py"):
            shutil.copy2(SCRIPTS / name, self.repo / "scripts" / name)
        (self.repo / ".gitignore").write_text(".build/\n")
        self.write_run("main")
        self.commit("Start")
        self.git("push", "-q", "origin", "HEAD:main")
        self.git("switch", "-q", "-c", "topic")
        self.write_run("branch")
        self.commit("Change the app")
        tools = top / "bin"
        tools.mkdir()
        (tools / "xcrun").write_text('#!/bin/bash\necho "$*" >> "$CALLS"\n'
                                     '[ "$2" != list ] || cat "$DEVICES"\n')
        (tools / "xcrun").chmod(0o755)
        self.calls = top / "calls"
        self.calls.touch()
        devices = top / "devices.json"
        devices.write_text('{"devices": {"ios": ['
                           '{"name": "PlusPlus Shared 1", "udid": "OWN", "state": "Booted"},'
                           '{"name": "PlusPlus Shared 2", "udid": "OTHER", "state": "Booted"}]}}')
        claims = self.repo / ".git" / "plusplus-shared-simulators"
        claims.mkdir()
        for name, checkout in (("1", self.repo), ("2", top)):
            (claims / f"PlusPlus Shared {name}").write_text(json.dumps({"checkout": str(checkout), "new": False}))
        self.env = {"PATH": f"{tools}:/usr/bin:/bin", "HOME": os.environ["HOME"],
                    "CALLS": str(self.calls), "DEVICES": str(devices), **GIT_ENV}

    def tearDown(self):
        self.dir.cleanup()

    def git(self, *args):
        return subprocess.run(["git", *args], cwd=self.repo, env={**os.environ, **GIT_ENV},
                              capture_output=True, text=True, check=True).stdout.strip()

    def write_run(self, label):
        run = self.repo / "scripts" / "run.sh"
        run.write_text(FAKE_RUN % label)
        run.chmod(0o755)

    def commit(self, message):
        self.git("add", "-A")
        self.git("commit", "-q", "-m", message)

    def sim(self, *args, stdin=None, env=None):
        return subprocess.run([str(self.repo / "scripts" / "sim.sh"), *args], cwd=self.dir.name,
                              env={**self.env, **(env or {})}, input=stdin, capture_output=True,
                              text=True, timeout=60)

    def test_compare_keeps_mains_screenshot_beside_the_branchs_and_returns_to_the_branch(self):
        result = self.sim("compare", "shot")
        self.assertEqual(result.returncode, 0, result.stderr)
        main_shot, shot = result.stdout.split()
        self.assertEqual(Path(main_shot).read_text(), "main\n")
        self.assertEqual(Path(shot).read_text(), "branch\n")
        self.assertEqual(Path(main_shot).name, "shot.main.png")
        self.assertEqual(self.git("symbolic-ref", "--short", "HEAD"), "topic")

    def test_compare_returns_to_a_detached_commit_never_pushed(self):
        self.git("checkout", "-q", "--detach")
        self.write_run("verifier")
        self.commit("A test of the verifier's")
        unpushed = self.git("rev-parse", "HEAD")
        result = self.sim("compare")
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertEqual(self.git("rev-parse", "HEAD"), unpushed)
        self.assertEqual(Path(result.stdout.split()[1]).read_text(), "verifier\n")

    def test_compare_returns_to_the_branch_when_mains_run_fails(self):
        result = self.sim("compare", env={"FAIL_ON": "echo main"})
        self.assertNotEqual(result.returncode, 0)
        self.assertEqual(self.git("symbolic-ref", "--short", "HEAD"), "topic")
        self.assertEqual(self.git("status", "--porcelain"), "")

    def test_compare_refuses_uncommitted_changes_untracked_files_too_and_runs_nothing(self):
        for path, text in (("scripts/run.sh", "#!/bin/bash\nexit 1\n"), ("NewView.swift", "")):
            with self.subTest(path):
                self.git("checkout", "-q", "--", ".")
                (self.repo / path).write_text(text)
                result = self.sim("compare")
                self.assertEqual(result.returncode, 1)
                self.assertIn("commit the changes first", result.stderr)
                self.assertEqual(self.git("symbolic-ref", "--short", "HEAD"), "topic")
                self.assertFalse((self.repo / ".build/screenshots").exists())

    def stop(self, agent_type, cwd):
        event = {"hook_event_name": "SubagentStop", "agent_type": agent_type, "cwd": str(cwd)}
        result = self.sim("subagent-stop", stdin=json.dumps(event),
                          env={"PLUSPLUS_SIMULATOR": "PlusPlus Shared 2"})
        self.assertEqual(result.returncode, 0, result.stderr)
        return [line for line in self.calls.read_text().splitlines() if "shutdown" in line]

    def test_a_builders_stop_shuts_down_its_checkouts_simulator_and_no_other(self):
        self.assertEqual(self.stop("builder", self.repo / "scripts"), ["simctl shutdown OWN"])

    def test_another_agents_stop_a_cwd_outside_a_checkout_or_no_event_shuts_down_nothing(self):
        self.assertEqual(self.stop("reviewer", self.repo), [])
        self.assertEqual(self.stop("verifier", self.dir.name), [])
        for stdin in ("not json", "[1]"):
            with self.subTest(stdin):
                result = self.sim("subagent-stop", stdin=stdin)
                self.assertEqual((result.returncode, result.stdout, result.stderr), (0, "", ""))
        self.assertNotIn("shutdown", self.calls.read_text())


if __name__ == "__main__":
    unittest.main()
