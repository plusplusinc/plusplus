#!/usr/bin/env python3
"""scripts/shared-simulators.py, run whole from checkouts of a scratch clone against a fake xcrun
that keeps its simulators in a file, so no real simulator is read, booted, or deleted.

    python3 scripts/shared-simulators-test.py    # scripts/test.sh runs it
"""
import json
import os
import shutil
import subprocess
import sys
import tempfile
import time
import unittest
from pathlib import Path

SCRIPT = Path(__file__).resolve().parent / "shared-simulators.py"
WATCH = "Apple Watch SE 3 (40mm)"
ONE, TWO = "PlusPlus Shared 1", "PlusPlus Shared 2"
# Acts on devices.json beside it, which holds the simulators as simctl lists them, as simctl acts on
# the Mac's, and logs each change. Most calls are lists, which need no Python to answer.
FAKE_XCRUN = """#!/bin/sh
here=${0%/*}
case "$2 $3" in
    "list devices") exec cat "$here/devices.json" ;;
    "list runtimes") exec cat "$here/runtimes.json" ;;
esac
shift
exec python3 "$here/change.py" "$@"
"""
FAKE_CHANGE = """import json, sys
from pathlib import Path
here, args = Path(__file__).parent, sys.argv[1:]
store = here / "devices.json"
listed = json.loads(store.read_text())["devices"]
with open(here / "log", "a") as log:
    print(*args, file=log)
if args[0] == "create":
    if (here / "fail-create").exists():
        sys.exit("no space")
    listed.setdefault(args[3], []).append({"name": args[1], "udid": f"UDID-{sum(map(len, listed.values()))}",
                                           "state": "Shutdown", "dataPath": ""})
for devices in list(listed.values()):
    for d in list(devices):
        if d["udid"] == args[1]:
            if args[0] == "shutdown": d["state"] = "Shutdown"
            if args[0] in ("delete", "upgrade"): devices.remove(d)
            if args[0] == "upgrade": listed.setdefault(args[2], []).append(d)
store.write_text(json.dumps({"devices": listed}))
"""


def runtime(version, *types):
    return {"identifier": f"iOS-{version}", "version": version, "isAvailable": True,
            "supportedDeviceTypes": [{"name": t, "identifier": f"type.{t}"} for t in types]}


class Shared(unittest.TestCase):
    env = {k: v for k, v in os.environ.items() if not k.startswith(("PLUSPLUS_", "GIT_"))}
    env.update(PLUSPLUS_SIM_WAIT_SECONDS="0", GIT_CONFIG_GLOBAL=os.devnull, GIT_CONFIG_NOSYSTEM="1")

    @classmethod
    def setUpClass(cls):
        """The clone, its worktrees a, b, and c, and the fake xcrun, which each test works in a copy
        of: git takes several times as long to make them. The copies link to the one fake, since
        macOS checks each new script before it first runs."""
        folder = Path(os.path.realpath(tempfile.mkdtemp()))
        cls.addClassCleanup(shutil.rmtree, folder)
        cls.fixture = folder / "fixture"
        (cls.fixture / "fake").mkdir(parents=True)
        (folder / "xcrun").write_text(FAKE_XCRUN)
        (folder / "xcrun").chmod(0o755)
        (cls.fixture / "fake/xcrun").symlink_to(folder / "xcrun")
        (cls.fixture / "fake/change.py").write_text(FAKE_CHANGE)
        clone = cls.fixture / "clone"
        cls.git("init", "--quiet", "-b", "main", clone)
        cls.git("-C", clone, "-c", "user.name=t", "-c", "user.email=t@example.com",
                "commit", "--quiet", "--allow-empty", "-m", "base")
        for name in "abc":
            cls.git("-C", clone, "worktree", "add", "--quiet", "--detach", cls.fixture / name)

    def setUp(self):
        self.tmp = Path(os.path.realpath(tempfile.mkdtemp()))
        self.addCleanup(shutil.rmtree, self.tmp)
        shutil.copytree(self.fixture, self.tmp, symlinks=True, dirs_exist_ok=True)
        self.clone, self.fake = self.tmp / "clone", self.tmp / "fake"
        # A worktree and its clone name each other by their whole paths.
        for path in (*self.tmp.glob("[abc]/.git"), *self.clone.glob(".git/worktrees/*/gitdir")):
            path.write_text(path.read_text().replace(str(self.fixture), str(self.tmp)))
        self.a, self.b, self.c = (self.tmp / name for name in "abc")
        self.claims = self.clone / ".git" / "plusplus-shared-simulators"
        self.devices([])
        self.runtimes(runtime("27.2", "iPhone 17", WATCH))
        self.env = {**self.env, "PATH": f"{self.fake}{os.pathsep}{os.environ['PATH']}"}

    @classmethod
    def git(cls, *args):
        subprocess.run(["git", *map(str, args)], env=cls.env, check=True, capture_output=True)

    def devices(self, devices=None):
        store = self.fake / "devices.json"
        if devices is not None:
            listed = {}
            for d in devices:
                listed.setdefault(d["runtime"], []).append({k: v for k, v in d.items() if k != "runtime"})
            store.write_text(json.dumps({"devices": listed}))
        return {d["name"]: {**d, "runtime": runtime}
                for runtime, some in json.loads(store.read_text())["devices"].items() for d in some}

    def boot(self, name):
        self.devices([{**d, "state": "Booted"} if d["name"] == name else d for d in self.devices().values()])

    def runtimes(self, *runtimes):
        (self.fake / "runtimes.json").write_text(json.dumps({"runtimes": runtimes}))

    def log(self):
        """The changes made to simulators since the last look."""
        log = self.fake / "log"
        lines = log.read_text().splitlines() if log.exists() else []
        log.write_text("")
        return lines

    def run_from(self, checkout, *args, status=0, **env):
        # Without -I, with which Apple's Python compiles its library again at each start.
        result = subprocess.run([sys.executable, str(SCRIPT), str(checkout), *args],
                                env={**self.env, **env}, capture_output=True, text=True, timeout=60)
        self.assertEqual(result.returncode, status, result.stdout + result.stderr)
        return result.stderr + result.stdout

    def claim(self, checkout, *args):
        """(udid, state, new or kept, name)"""
        return self.run_from(checkout, "claim", *args).splitlines()[-1].split(" ", 3)

    def age(self, name, minutes):
        os.utime(self.claims / name, (time.time() - minutes * 60,) * 2)

    def test_two_checkouts_hold_different_simulators_and_a_third_is_told_who_has_them(self):
        self.assertEqual(self.claim(self.a)[3], ONE)
        self.assertEqual(self.claim(self.b)[3], TWO)
        out = self.run_from(self.c, "claim", status=75)
        self.assertIn(f"{ONE}: {self.a}", out)
        self.assertIn(f"{TWO}: {self.b}", out)

    def test_a_checkout_keeps_the_simulator_it_holds_which_is_new_until_cleaned(self):
        udid, state, new, name = self.claim(self.a)
        self.assertEqual((state, new), ("Shutdown", "new"))
        self.assertEqual(self.claim(self.a)[2], "new")  # a run that stopped before cleaning
        self.run_from(self.a, "cleaned", name)
        self.boot(name)
        self.log()
        self.assertEqual(self.claim(self.a), [udid, "Booted", "kept", name])
        self.assertEqual(self.log(), [])

    def test_one_given_back_is_shut_down_and_goes_to_the_next_as_new_with_the_same_id(self):
        udid, _, _, name = self.claim(self.a)
        self.claim(self.b)
        self.run_from(self.a, "cleaned", name)
        self.boot(name)
        self.log()
        self.assertIn(f'gave back "{name}"', self.run_from(self.a, "release"))
        self.assertEqual(self.log(), [f"shutdown {udid}"])
        self.assertEqual(self.claim(self.c), [udid, "Shutdown", "new", name])
        self.assertEqual(self.log(), [])  # nothing made, nothing deleted

    def test_release_leaves_another_checkouts_simulator_alone(self):
        self.claim(self.a)
        self.boot(ONE)
        self.log()
        self.assertEqual(self.run_from(self.b, "release"), "")
        self.assertEqual(self.log(), [])
        self.assertIn(ONE, self.run_from(self.a, "held"))

    def test_an_idle_one_goes_to_a_checkout_that_waits_and_its_old_holder_is_told(self):
        udid = self.claim(self.a)[0]
        self.claim(self.b)
        self.boot(ONE)
        self.log()
        self.age(ONE, 31)
        self.assertEqual(self.claim(self.c), [udid, "Shutdown", "new", ONE])
        self.assertEqual(self.log(), [f"shutdown {udid}"])
        self.assertIn("doesn't hold an iPhone simulator", self.run_from(self.a, "held", status=1))
        self.assertIn(f"doesn't hold {ONE}", self.run_from(self.a, "held", ONE, status=1))

    def test_a_free_one_is_lent_before_an_idle_one_is_taken(self):
        self.claim(self.a)
        self.age(ONE, 31)
        self.assertEqual(self.claim(self.b)[3], TWO)

    def test_an_idle_one_whose_checkout_runs_xcodebuild_is_kept(self):
        self.claim(self.a)
        self.claim(self.b)
        self.age(ONE, 31)
        test = subprocess.Popen(["sh", "-c", "sleep 60; true", "xcodebuild", f"{self.a}/PlusPlus.xcodeproj"])
        self.addCleanup(test.wait)
        self.addCleanup(test.kill)
        self.run_from(self.c, "claim", status=75)

    def test_a_worktrees_xcodebuild_does_not_keep_the_main_checkouts(self):
        worktree = self.clone / ".claude" / "worktrees" / "d"
        self.git("-C", self.clone, "worktree", "add", "--quiet", "--detach", worktree)
        self.claim(self.clone)
        self.claim(self.b)
        self.age(ONE, 31)
        test = subprocess.Popen(["sh", "-c", "sleep 60; true", "xcodebuild", f"{worktree}/PlusPlus.xcodeproj",
                                 f"{worktree}/.build"])
        self.addCleanup(test.wait)
        self.addCleanup(test.kill)
        self.assertEqual(self.claim(self.c)[3], ONE)

    def test_only_its_holder_marks_one_cleaned(self):
        self.claim(self.a)
        self.run_from(self.b, "cleaned", ONE)
        self.assertEqual(self.claim(self.a)[2], "new")

    def test_a_persons_simulator_needs_no_holding_and_a_missing_one_fails(self):
        self.devices([self.old("iPhone 17 Pro")])
        self.assertEqual(self.run_from(self.a, "held", "iPhone 17 Pro"), "OLD-iPhone 17 Pro iPhone 17 Pro\n")
        self.assertIn("no simulator is named", self.run_from(self.a, "held", "iPhone 3G", status=1))

    def test_builds_and_claims_at_once_make_one_simulator_of_each_name(self):
        runs = [subprocess.Popen([sys.executable, str(SCRIPT), str(checkout), command], env=self.env,
                                 stdout=subprocess.DEVNULL)
                for checkout, command in ((self.a, "any"), (self.b, "any"), (self.c, "claim"), (self.a, "claim"))]
        self.assertEqual([run.wait(60) for run in runs], [0] * 4)
        made = [d["name"] for some in json.loads((self.fake / "devices.json").read_text())["devices"].values()
                for d in some]
        self.assertEqual(sorted(made), [ONE, TWO])

    def test_held_counts_as_use(self):
        self.claim(self.a)
        self.claim(self.b)
        self.age(ONE, 29)
        self.run_from(self.a, "held")
        self.assertLess(time.time() - (self.claims / ONE).stat().st_mtime, 60)

    def test_one_whose_checkout_is_gone_is_lent_at_once(self):
        self.claim(self.a)
        self.claim(self.b)
        shutil.rmtree(self.a)
        self.assertEqual(self.claim(self.c)[3], ONE)

    def test_a_newer_runtime_moves_the_simulator_and_keeps_its_id(self):
        udid = self.claim(self.a)[0]
        self.run_from(self.a, "release")
        self.runtimes(runtime("27.9", "iPhone 17"), runtime("27.10", "iPhone 17"), runtime("28.0", "iPhone 19"))
        self.log()
        self.assertEqual(self.claim(self.a)[0], udid)
        self.assertEqual(self.log(), [f"upgrade {udid} iOS-27.10"])

    def test_a_simulator_that_cannot_be_made_leaves_no_claim_behind(self):
        (self.fake / "fail-create").touch()
        self.assertIn("no space", self.run_from(self.a, "claim", status=1))
        self.assertIn("no shared simulator is in use", self.run_from(self.a, "list"))
        self.assertIn("no installed runtime runs", self.run_from(self.a, "claim", "iPhone 3G", status=1))
        self.assertIn("no shared simulator is in use", self.run_from(self.a, "list"))

    def test_another_device_type_has_one_simulator_held_beside_an_iphone(self):
        self.claim(self.a)
        name = f"PlusPlus Shared {WATCH}"
        self.assertEqual(self.claim(self.a, WATCH)[3], name)
        self.assertIn(ONE, self.run_from(self.a, "held"))
        self.assertIn(name, self.run_from(self.a, "held", name))
        self.assertEqual(self.claim(self.a, name)[3], name)
        self.run_from(self.b, "claim", WATCH, status=75)
        self.run_from(self.b, "claim", ONE, status=75)  # by name it never gets the free one instead
        self.run_from(self.a, "release")
        self.assertEqual(self.claim(self.b, WATCH)[3], name)

    def test_a_build_names_a_simulator_without_holding_it(self):
        self.assertEqual(self.run_from(self.a, "any"), f"{ONE}\n")
        self.assertEqual(self.run_from(self.b, "any"), f"{ONE}\n")
        self.assertEqual(len(self.devices()), 1)
        self.assertIn("no shared simulator is in use", self.run_from(self.a, "list"))

    def old(self, name, state="Shutdown", hours=2):
        """A simulator from before the sharing, last booted or shut down that long ago."""
        data = self.tmp / "devices" / name / "data"
        data.mkdir(parents=True)
        plist = data.parent / "device.plist"
        plist.touch()
        os.utime(plist, (time.time() - hours * 3600,) * 2)
        return {"name": name, "udid": f"OLD-{name}", "state": state, "runtime": "iOS-27.2", "dataPath": str(data)}

    def test_tidy_deletes_the_shut_down_simulators_from_before_and_no_other(self):
        self.claim(self.a)
        self.devices([*self.devices().values(), self.old("PlusPlus topic"), self.old("PlusPlus topic narrow"),
                      self.old("PlusPlus running", "Booted"), self.old("PlusPlus recent", hours=0.5),
                      self.old("iPhone 17"), self.old(WATCH),
                      {**self.old("PlusPlus vanished"), "dataPath": str(self.tmp / "gone" / "data")}])
        self.log()
        names = ["PlusPlus topic", "PlusPlus topic narrow"]
        said = "".join(f'tidy: delete simulator "{name}"\n' for name in names)
        self.assertEqual(self.run_from(self.a, "tidy", "--dry-run"), said)
        self.assertEqual(self.log(), [])
        self.assertEqual(self.run_from(self.a, "tidy"), said)
        self.assertEqual(self.log(), [f"delete OLD-{name}" for name in names])

    def test_tidy_gives_back_the_unused_and_moves_only_the_free_to_a_newer_runtime(self):
        udid = self.claim(self.a)[0]
        self.claim(self.b)
        self.boot(ONE)
        self.boot(TWO)
        self.age(ONE, 45)
        self.runtimes(runtime("27.3", "iPhone 17"))
        self.log()
        out = self.run_from(self.c, "tidy")
        self.assertIn(f'tidy: give back simulator "{ONE}", unused for 45m', out)
        self.assertEqual(self.log(), [f"shutdown {udid}", f"upgrade {udid} iOS-27.3"])
        self.assertIn(TWO, self.run_from(self.b, "held"))


if __name__ == "__main__":
    unittest.main()
