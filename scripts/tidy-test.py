#!/usr/bin/env python3
"""scripts/tidy.sh, run whole in a scratch clone against a fake xcrun and gh, so no real simulator
is read or deleted and nothing reaches the network. What it does with simulators is
scripts/shared-simulators-test.py's.

    python3 scripts/tidy-test.py    # scripts/test.sh runs it
"""
import json
import os
import shutil
import subprocess
import tempfile
import time
import unittest
from pathlib import Path
from unittest import mock

ROOT = Path(__file__).resolve().parent.parent

HOUR = 3600
DAY = 24 * HOUR
# Stands in for xcrun: answers tidy's reads from devices.json beside it, and writes every call to
# xcrun.log in place of acting, so a test reads there which simulators tidy deleted or shut down.
FAKE_XCRUN = """#!/usr/bin/env python3
import json, os, sys
here, args = os.path.dirname(os.path.abspath(__file__)), sys.argv[1:]
with open(os.path.join(here, "xcrun.log"), "a") as log:
    print(*args, file=log)
iphone = {"identifier": "com.apple.CoreSimulator.SimDeviceType.iPhone-17"}
iphone["name"] = "iPhone 17"
runtimes = [{"platform": "iOS", "isAvailable": True, "version": "27.2", "identifier": "iOS-27-2",
             "supportedDeviceTypes": [iphone]}]
if args == ["--sdk", "iphonesimulator", "--show-sdk-version"]:
    print("27.2")
elif args[:2] == ["simctl", "list"]:
    devices = json.load(open(os.path.join(here, "devices.json")))
    listed = {}
    for device in devices:
        listed.setdefault(device.pop("runtime", "iOS-27-2"), []).append(device)
    print(json.dumps({"devices": listed, "runtimes": runtimes}))
elif args[:3] == ["simctl", "runtime", "list"]:
    print(json.dumps({"old": {"identifier": "OLD-IMAGE", "version": "27.0",
                              "platformIdentifier": "com.apple.platform.iphonesimulator"}}
                     if os.path.exists(os.path.join(here, "old-runtime")) else {}))
"""
# Stands in for lsof: the real one, but over the test's own child processes (tidy, and any the
# test starts), since every process on the Mac takes it about a second, most of a tidy run.
# The Mac's pgrep leaves out its own ancestors, tidy among them, unless given -a; Linux's never
# does, and its -a prints more than the pid. nightly-tooling-test.py holds a copy.
FAKE_LSOF = """#!/bin/sh
[ "$(uname)" = Darwin ] && all=-a lsof=/usr/sbin/lsof || all= lsof=/usr/bin/lsof
pids=$(pgrep $all -P "$TIDY_TEST_PID" | paste -sd , -)
[ -n "$pids" ] || { echo "fake lsof: no child of $TIDY_TEST_PID" >&2; exit 1; }
exec "$lsof" "$@" -p "$pids"
"""
READS = ("simctl list", "simctl runtime list", "--sdk")
SWEEP = "simctl delete unavailable"  # tidy's last step, for simulators left without a runtime


class Tidy(unittest.TestCase):
    """scripts/tidy.sh in a clone of its own: a main checkout, "clone", with a local origin, and
    a worktree per simulator() call."""

    def setUp(self):
        # git lists a worktree by its real path, and tidy compares that with its own.
        self.tmp = os.path.realpath(tempfile.mkdtemp())
        self.addCleanup(shutil.rmtree, self.tmp)
        self.clone = os.path.join(self.tmp, "clone")
        self.fake = os.path.join(self.tmp, "fake")
        self.devices = []
        os.makedirs(os.path.join(self.clone, "scripts"))
        os.makedirs(self.fake)
        for script in ("tidy.sh", "common.sh", "shared-simulators.py"):
            shutil.copy(ROOT / "scripts" / script, os.path.join(self.clone, "scripts"))
        for name, text in (("xcrun", FAKE_XCRUN), ("gh", "#!/bin/sh\n"), ("lsof", FAKE_LSOF)):  # gh: no merged PRs
            path = os.path.join(self.fake, name)
            Path(path).write_text(text)
            os.chmod(path, 0o755)
        # A night card's claude runs with the night's pre-push hook in GIT_CONFIG_*, which refuses
        # the push to this scratch origin (as it did nightly-tooling-test.py's, #150).
        self.env = {key: value for key, value in os.environ.items()
                    if not key.startswith(("PLUSPLUS_", "GIT_CONFIG_"))}
        self.env.update(
            PATH=self.fake + os.pathsep + os.environ["PATH"], TIDY_TEST_PID=str(os.getpid()),
            GIT_CONFIG_GLOBAL=os.devnull, GIT_CONFIG_NOSYSTEM="1",
            GIT_AUTHOR_NAME="t", GIT_AUTHOR_EMAIL="t@example.com",
            GIT_COMMITTER_NAME="t", GIT_COMMITTER_EMAIL="t@example.com")
        origin = os.path.join(self.tmp, "origin.git")
        self.git("init", "--quiet", "-b", "main")
        self.git("add", "scripts")
        self.git("commit", "--quiet", "-m", "scripts")
        self.git("init", "--quiet", "--bare", origin)
        self.git("remote", "add", "origin", origin)
        self.git("push", "--quiet", "origin", "main")

    def git(self, *args):
        return subprocess.run(["git", "-C", self.clone, *args], env=self.env, check=True,
                              capture_output=True, text=True).stdout

    def simulator(self, name):
        """A simulator "PlusPlus <name>" from before they were shared, shut down two hours ago."""
        data = os.path.join(self.tmp, "devices", name, "data")
        os.makedirs(data)
        plist = Path(data).parent / "device.plist"
        plist.touch()
        os.utime(plist, (time.time() - 2 * HOUR,) * 2)
        self.devices.append({"name": f"PlusPlus {name}", "udid": f"UDID-{name}", "state": "Shutdown",
                             "dataPath": data})

    def topic(self, name):
        """A worktree on a branch of its own, fresh, so tidy keeps it."""
        self.git("worktree", "add", "--quiet", "-b", name, self.worktree(name))

    def worktree(self, name):
        return os.path.join(self.clone, ".claude", "worktrees", name)

    def run_script(self, script, *args, checkout=None, status=0, **env):
        """Runs a checkout's copy of a script, the main checkout's unless one is given; returns
        what it printed and the xcrun calls that were not reads."""
        Path(self.fake, "devices.json").write_text(json.dumps(self.devices))
        log = Path(self.fake, "xcrun.log")
        log.write_text("")
        result = subprocess.run([os.path.join(checkout or self.clone, "scripts", script), *args],
                                env={**self.env, **env}, capture_output=True, text=True, timeout=60)
        self.assertEqual(result.returncode, status, result.stderr)
        return result.stdout + result.stderr, [c for c in log.read_text().splitlines() if not c.startswith(READS)]

    def tidy(self, *args, **env):
        """Runs tidy; returns what it printed and the xcrun calls that were not reads."""
        return self.run_script("tidy.sh", *args, **env)

    def test_a_push_hook_in_the_environment_does_not_reach_the_scratch_clone(self):
        hooks = os.path.join(self.tmp, "hooks")
        os.makedirs(hooks)
        Path(hooks, "pre-push").write_text("#!/bin/sh\nexit 1\n")
        os.chmod(os.path.join(hooks, "pre-push"), 0o755)
        night = {"GIT_CONFIG_COUNT": "1", "GIT_CONFIG_KEY_0": "core.hooksPath", "GIT_CONFIG_VALUE_0": hooks}
        with mock.patch.dict(os.environ, night):
            other = Tidy("test_a_push_hook_in_the_environment_does_not_reach_the_scratch_clone")
            self.addCleanup(other.doCleanups)
            other.setUp()  # its push to the scratch origin raises when the hook runs
        self.assertIn("main", other.git("ls-remote", "origin"))

    def test_tidy_run_from_a_worktree_tidies_through_the_main_checkout(self):
        self.simulator("topic")
        self.topic("runner")
        out, acts = self.run_script("tidy.sh", checkout=self.worktree("runner"))
        self.assertIn('tidy: delete simulator "PlusPlus topic"', out)
        self.assertEqual(acts, ["simctl delete UDID-topic", SWEEP])

    def test_an_older_runtime_stays_while_a_held_shared_simulator_is_on_it(self):
        Path(self.fake, "old-runtime").touch()
        self.devices.append({"name": "PlusPlus Shared 1", "udid": "HELD", "state": "Booted", "runtime": "iOS-27-0"})
        claims = Path(self.clone, ".git", "plusplus-shared-simulators")
        claims.mkdir()
        claim = claims / "PlusPlus Shared 1"
        claim.write_text(json.dumps({"checkout": self.clone, "new": False}))
        out, acts = self.tidy()
        self.assertIn("tidy: kept the older simulator runtimes: PlusPlus Shared 1", out)
        self.assertEqual(acts, [])
        self.devices[-1]["runtime"] = "iOS-27-2"
        out, acts = self.tidy()
        self.assertEqual(acts, ["simctl runtime delete OLD-IMAGE", SWEEP])

    def commit(self, checkout, files, executable=False):
        """Writes `files`, a name's text or bytes, or None to delete it, and commits them."""
        for name, text in files.items():
            path = Path(checkout, name)
            if text is None:
                path.unlink()
            else:
                path.write_bytes(text) if isinstance(text, bytes) else path.write_text(text)
                path.chmod(0o755 if executable else 0o644)
        self.git("-C", checkout, "add", "-A", "--", *files)
        self.git("-C", checkout, "commit", "--quiet", "-m", "change")

    def agent(self, name, files, age=2 * DAY, executable=False, detach=False):
        """A worktree "agent-<name>" from main, as Claude Code makes one, its one commit `files`,
        last touched `age` ago."""
        path = self.worktree(f"agent-{name}")
        self.git("worktree", "add", "--quiet", "-b", f"worktree-agent-{name}", path)
        self.commit(path, files, executable)
        if detach:
            self.git("-C", path, "checkout", "--quiet", "--detach")
        # Its files older still, and the index refreshed to match, or tidy's `git status` rewrites it.
        for top, _, files_there in os.walk(path):
            for file in files_there:
                os.utime(os.path.join(top, file), (time.time() - age - 60,) * 2)
        self.git("-C", path, "status", "--porcelain")
        for state in ("HEAD", "index", "logs/HEAD"):
            os.utime(os.path.join(self.clone, ".git", "worktrees", f"agent-{name}", state), (time.time() - age,) * 2)
        return path

    def test_an_agent_worktree_goes_once_every_line_its_commits_add_is_on_main(self):
        long, extra = 'let landed = Workout(name: "Upper body")\n', "let missing = Workout()\n"
        self.commit(self.clone, {"a.txt": "base\n}\n", "b.txt": "a file renamed on both\n",
                                 "gone.txt": "deleted on both\n", "art.bin": b"\0\1"})
        self.git("push", "--quiet", "origin", "main")
        landed = {"a.txt": f"base\n}}\n{long}}}\n", "b.txt": None, "c.txt": "a file renamed on both\n",
                  "gone.txt": None}
        self.agent("landed", landed)
        self.agent("fresh", landed, age=HOUR)
        self.agent("detached", landed, detach=True)  # no branch keeps its commit, so it stays
        self.agent("taken", {"a.txt": f"}}\n{long}"})
        self.agent("missing", {"a.txt": f"base\n}}\n{long}{extra}"})
        self.agent("twice", {"a.txt": f"base\n}}\n{long}{long}"})
        self.agent("brace", {"a.txt": "base\n}\n}\n"})
        self.agent("trim", {"a.txt": "}\n"})
        self.agent("new", {"new.txt": long})
        self.agent("binary", {"art.bin": b"\0\2"})
        self.agent("mode", {"a.txt": "base\n}\n"}, executable=True)
        topic = self.worktree("topic")  # a person's, so the rule leaves it to its PR
        self.git("worktree", "add", "--quiet", "-b", "topic", topic)
        self.commit(topic, landed)
        self.commit(self.clone, {**landed, "a.txt": f"main's own line\nbase\n}}\n{long}}}\n"})
        self.git("push", "--quiet", "origin", "main")

        out, acts = self.tidy("--dry-run")
        kept = {name: why for name, why in
                (line.removeprefix(f"tidy: kept {self.worktree('agent-')}").split(": ", 1)
                 for line in out.splitlines() if line.startswith(f"tidy: kept {self.worktree('agent-')}"))}
        self.assertEqual(kept, {
            "missing": "1 line(s) its commits add are not on origin/main, the first in a.txt: let missing = Workout()",
            "twice": "1 line(s) its commits add are not on origin/main, the first in a.txt: " + long.strip(),
            "brace": "its commits add no line of 20 characters or more, too few to tell their work is on origin/main",
            "taken": "1 line(s) its commits take out are still on origin/main, the first in a.txt: base",
            "trim": "its commits add no non-blank line to a.txt, so lines on origin/main cannot show it landed",
            "new": "its commits change new.txt, which origin/main lacks",
            "binary": "its commits change the binary file art.bin, and origin/main has another",
            "mode": "its commits give a.txt mode 100755, and origin/main has 100644",
        }, out)
        self.assertIn(f"tidy: git worktree remove {self.worktree('agent-landed')}\n", out)
        self.assertNotIn("git branch -D", out)  # no merged PR holds its commit, so it stays
        self.assertNotIn("topic", out)
        self.assertNotIn("agent-fresh", out)
        self.assertNotIn("agent-detached", out)

    def test_a_worktree_folder_deleted_by_hand_is_pruned_and_tidy_finishes(self):
        self.topic("by-hand")
        self.topic("held")
        self.git("worktree", "lock", self.worktree("held"))  # prune leaves a locked one
        detached = self.worktree("detached")
        self.git("worktree", "add", "--quiet", "--detach", detached)
        self.commit(detached, {"x.txt": "a commit no branch holds\n"})
        head = self.git("-C", detached, "rev-parse", "HEAD").strip()
        for name in ("by-hand", "held", "detached"):
            shutil.rmtree(self.worktree(name))
        out, acts = self.tidy()
        self.assertIn(f"tidy: kept {detached}: its folder is gone, and it was detached at {head},"
                      " which no branch holds\n", out)
        self.assertIn("tidy: prune worktrees whose folder is gone: by-hand\n", out)
        self.assertIn(f"tidy: kept {self.worktree('held')}: git can't read it", out)
        self.assertIn(f"tidy: kept {detached}: git can't read it", out)
        self.assertEqual(acts, [SWEEP])  # it ran to the end
        listed = self.git("worktree", "list")
        self.assertNotIn("by-hand", listed)
        self.assertIn(head[:7], listed)

    def test_an_idle_agent_worktree_s_build_folders_go_and_the_rest_stays(self):
        unlanded = {"x.txt": "a line only this agent's branch holds\n"}
        names = ("idle", "fresh", "locked", "built", "used", "named")
        for name in names:
            self.agent(name, unlanded, age=HOUR if name == "fresh" else 2 * DAY)
        topic = self.worktree("topic")  # a session's, never an agent's
        self.git("worktree", "add", "--quiet", "-b", "topic", topic)
        build = ("DerivedData/Build/x", "DerivedData/Logs/x", "dd-sim/Build/x", "dd-sim/Logs/x",
                 "spm/workspace-state.json", ".freeing-old/x", "screenshots/a.png", "rec/Build/x")
        for path in [self.worktree(f"agent-{name}") for name in names] + [topic]:
            for file in build:
                Path(path, ".build", file).parent.mkdir(parents=True, exist_ok=True)
                Path(path, ".build", file).write_text("x\n")
            for top, folders, files in os.walk(os.path.join(path, ".build"), topdown=False):
                for name in folders + files + [""]:
                    os.utime(os.path.join(top, name), (time.time() - 2 * DAY,) * 2)
        Path(self.worktree("agent-built"), ".build/results").mkdir()  # a build ran today
        self.git("worktree", "lock", self.worktree("agent-locked"))
        for state in ("HEAD", "index", "logs/HEAD"):
            os.utime(os.path.join(self.clone, ".git", "worktrees", "topic", state), (time.time() - 2 * DAY,) * 2)
        used = subprocess.Popen(["sleep", "60"], cwd=self.worktree("agent-used"))
        named = subprocess.Popen(["sh", "-c", "sleep 60; true", self.worktree("agent-named") + "/x"])
        for process in (used, named):
            self.addCleanup(process.wait)
            self.addCleanup(process.kill)

        out, _ = self.tidy()
        idle = self.worktree("agent-idle")
        self.assertEqual(sorted(line for line in out.splitlines() if ".build" in line), [
            f"tidy: delete {idle}/.build/.freeing-old, idle 2d",
            f"tidy: delete {idle}/.build/DerivedData, idle 2d",
            f"tidy: delete {idle}/.build/dd-sim, idle 2d",
            f"tidy: delete {idle}/.build/spm, idle 2d",
            f"tidy: kept {self.worktree('agent-named')}/.build: a running command names it",
            f"tidy: kept {self.worktree('agent-used')}/.build: sleep (pid {used.pid}) works in it",
        ])
        self.assertEqual(sorted(os.listdir(os.path.join(idle, ".build"))), ["rec", "screenshots"])
        self.assertTrue(Path(idle, "x.txt").exists())
        for kept in ("agent-fresh", "agent-locked", "agent-built", "agent-used", "agent-named", "topic"):
            self.assertTrue(Path(self.worktree(kept), ".build/DerivedData/Build/x").exists(), kept)


if __name__ == "__main__":
    unittest.main()
