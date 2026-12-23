#!/usr/bin/env python3
"""scripts/stale-simulators.py's choice of which worktree simulators scripts/tidy.sh deletes,
against a scratch records folder, a fake device list, and fake running commands; and what
scripts/tidy.sh then does with that choice, run in a scratch clone against a fake xcrun and gh,
so no real simulator is read or deleted and nothing reaches the network.

    python3 scripts/stale-simulators-test.py    # scripts/test.sh runs it
"""
import importlib.util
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
spec = importlib.util.spec_from_file_location("stale", ROOT / "scripts" / "stale-simulators.py")
stale_simulators = importlib.util.module_from_spec(spec)
spec.loader.exec_module(stale_simulators)

NOW = 1_800_000_000
HOUR = 3600
DAY = 24 * HOUR
MAIN = "/clone/plusplus"
WORKTREE = "/clone/plusplus/.claude/worktrees/topic"


class Stale(unittest.TestCase):
    def setUp(self):
        self.records = tempfile.mkdtemp()
        self.addCleanup(shutil.rmtree, self.records)
        self.devices = []
        self.worktrees = [MAIN, WORKTREE]
        self.commands = ["/bin/zsh", "claude"]

    def record(self, name, age, state="Shutdown"):
        path = os.path.join(self.records, name)
        Path(path).touch()
        os.utime(path, (NOW - age, NOW - age))
        if state:
            self.devices.append({"name": f"PlusPlus {name}", "state": state})

    def stale(self, limit=DAY):
        old = stale_simulators.old_records(self.records, self.worktrees, limit, NOW)
        return list(stale_simulators.stale(old, self.devices, self.commands))

    def test_a_record_unused_two_days_is_stale_with_its_idle_time(self):
        self.record("topic", 2 * DAY)
        self.assertEqual(self.stale(), [("topic", 2 * DAY)])

    def test_a_record_used_within_the_day_is_not(self):
        self.record("topic", DAY - HOUR)
        self.assertEqual(self.stale(), [])

    def test_a_booted_simulator_is_not_deleted(self):
        self.record("topic", 2 * DAY, state="Booted")
        self.assertEqual(self.stale(), [])

    def test_a_worktree_running_xcodebuild_keeps_its_simulator(self):
        self.record("topic", 2 * DAY)
        self.commands.append(f"xcodebuild test -project {WORKTREE}/PlusPlus.xcodeproj")
        self.assertEqual(self.stale(), [])

    def test_xcodebuild_in_another_worktree_does_not_count(self):
        self.record("topic", 2 * DAY)
        self.commands.append(f"xcodebuild test -project {WORKTREE}-two/PlusPlus.xcodeproj")
        self.assertEqual(self.stale(), [("topic", 2 * DAY)])

    def test_the_main_checkout_is_never_stale(self):
        self.record("plusplus", 30 * DAY)
        self.assertEqual(self.stale(), [])

    def test_a_worktree_named_like_the_main_checkout_does_not_claim_its_simulator(self):
        self.worktrees.append("/clone/plusplus/.claude/worktrees/plusplus")
        self.record("plusplus", 30 * DAY)
        self.assertEqual(self.stale(), [])

    def test_the_boot_lock_is_not_a_record(self):
        self.record(".boot.lock", 30 * DAY, state=None)
        self.assertEqual(stale_simulators.old_records(self.records, self.worktrees, DAY, NOW), [])

    def test_a_shorter_limit_makes_a_two_hour_old_record_stale(self):
        self.record("topic", 2 * HOUR)
        self.assertEqual(self.stale(limit=HOUR), [("topic", 2 * HOUR)])

    def test_a_record_whose_worktree_is_gone_is_left_to_tidy_s_other_loop(self):
        self.record("gone", 2 * DAY)
        self.assertEqual(self.stale(), [])

    def test_a_record_without_a_simulator_is_skipped(self):
        self.record("topic", 2 * DAY, state=None)
        self.assertEqual(self.stale(), [])

    def test_a_name_matching_two_simulators_is_skipped(self):
        self.record("topic", 2 * DAY)
        self.devices.append({"name": "PlusPlus topic", "state": "Shutdown"})
        self.assertEqual(self.stale(), [])


# Stands in for xcrun: answers tidy's reads from devices.json beside it, and writes every call to
# xcrun.log in place of acting, so a test reads there which simulators tidy deleted or shut down.
FAKE_XCRUN = """#!/usr/bin/env python3
import json, os, sys
from pathlib import Path
here, args = os.path.dirname(os.path.abspath(__file__)), sys.argv[1:]
with open(os.path.join(here, "xcrun.log"), "a") as log:
    print(*args, file=log)
iphone = {"identifier": "com.apple.CoreSimulator.SimDeviceType.iPhone-17"}
runtimes = [{"platform": "iOS", "isAvailable": True, "version": "27.2", "supportedDeviceTypes": [iphone]}]
if args == ["--sdk", "iphonesimulator", "--show-sdk-version"]:
    print("27.2")
elif args[:2] == ["simctl", "list"]:
    if args[2] == "devices" and os.path.exists(os.path.join(here, "fail-list")):
        sys.exit("fake xcrun: the device list fails")
    devices = json.load(open(os.path.join(here, "devices.json")))
    # "<n> <udid> <record>": just before the nth device list, a script touches that record and
    # boots that simulator.
    boot, count = os.path.join(here, "boot-on-list"), os.path.join(here, "device-lists")
    if args[2] == "devices" and os.path.exists(boot):
        n, udid, record = Path(boot).read_text().split(maxsplit=2)
        lists = int(Path(count).read_text()) + 1 if os.path.exists(count) else 1
        Path(count).write_text(str(lists))
        if lists == int(n):
            Path(record).touch()
            for device in devices:
                if device["udid"] == udid:
                    device["state"] = "Booted"
            Path(here, "devices.json").write_text(json.dumps(devices))
    print(json.dumps({"devices": {"iOS-27-2": devices}, "runtimes": runtimes}))
elif args[:3] == ["simctl", "runtime", "list"]:
    print("{}")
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
        self.records = os.path.join(self.clone, ".git", "plusplus-simulators")
        self.devices = []
        os.makedirs(os.path.join(self.clone, "scripts"))
        os.makedirs(self.fake)
        for script in ("tidy.sh", "sim.sh", "common.sh", "stale-simulators.py"):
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
        os.makedirs(self.records)

    def git(self, *args):
        return subprocess.run(["git", "-C", self.clone, *args], env=self.env, check=True,
                              capture_output=True, text=True).stdout

    def simulator(self, name, age, state="Shutdown", worktree=True, record=True, udid=None):
        """A simulator "PlusPlus <name>", by default with a worktree of that name, fresh so tidy
        keeps it, and a record last used `age` seconds ago. Returns its udid."""
        udid = udid or f"UDID-{name.split()[0]}"
        if worktree:
            self.git("worktree", "add", "--quiet", "-b", f"branch-{len(self.devices)}",
                     os.path.join(self.clone, ".claude", "worktrees", name))
        if record:
            path = os.path.join(self.records, name)
            Path(path).touch()
            os.utime(path, (time.time() - age,) * 2)
        self.devices.append({"name": f"PlusPlus {name}", "udid": udid, "state": state})
        return udid

    def extra(self, name, state="Shutdown"):
        """A simulator "PlusPlus <name>" with no worktree or record of its own, as
        `scripts/sim.sh create` leaves one. Returns its udid."""
        return self.simulator(name, 0, state=state, worktree=False, record=False,
                              udid=f"UDID-{name.replace(' ', '-')}")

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

    def one_of_each(self):
        self.simulator("topic", 2 * DAY)
        self.simulator("odd name [x]*", 3 * DAY)
        self.simulator("booted", 2 * DAY, state="Booted")
        self.simulator("recent", 2 * HOUR)
        self.simulator("clone", 30 * DAY, worktree=False)  # the main checkout's own
        self.simulator("person", 30 * DAY, worktree=False, record=False)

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

    def test_a_dry_run_names_each_stale_simulator_and_its_idle_time_and_deletes_nothing(self):
        self.one_of_each()
        before = sorted(os.listdir(self.records))
        out, acts = self.tidy("--dry-run")
        self.assertEqual(sorted(line for line in out.splitlines() if "simulator" in line), [
            'tidy: delete simulator "PlusPlus odd name [x]*", unused for 72h',
            'tidy: delete simulator "PlusPlus topic", unused for 48h',
            'tidy: shut down simulator "PlusPlus booted", idle over 30m',
        ])
        self.assertNotIn("worktree remove", out)
        self.assertEqual(acts, [])
        self.assertEqual(sorted(os.listdir(self.records)), before)

    def test_a_run_deletes_the_stale_shut_down_worktree_simulators_and_their_records_alone(self):
        self.one_of_each()
        worktrees, branches = self.git("worktree", "list"), self.git("branch", "--list")
        out, acts = self.tidy()
        self.assertIn('tidy: delete simulator "PlusPlus topic", unused for 48h', out)
        # The booted one is only shut down, by the 30-minute rule.
        self.assertEqual(sorted(acts), sorted([
            "simctl delete UDID-topic", "simctl delete UDID-odd", "simctl shutdown UDID-booted", SWEEP]))
        self.assertEqual(sorted(os.listdir(self.records)), ["booted", "clone", "recent"])
        self.assertEqual(self.git("worktree", "list"), worktrees)
        self.assertEqual(self.git("branch", "--list"), branches)

    def test_delete_hours_in_the_environment_sets_the_limit(self):
        self.simulator("recent", 2 * HOUR)
        out, acts = self.tidy(PLUSPLUS_SIM_DELETE_HOURS="1")
        self.assertIn('tidy: delete simulator "PlusPlus recent", unused for 2h', out)
        self.assertEqual(acts, ["simctl delete UDID-recent", SWEEP])
        self.assertEqual(os.listdir(self.records), [])

    def test_a_stale_simulator_booted_by_the_time_it_would_be_deleted_is_kept_and_left_booted(self):
        udid = self.simulator("topic", 2 * DAY)
        # The first device list finds it stale; a script touches its record and boots it before
        # the second, the one that would delete it.
        Path(self.fake, "boot-on-list").write_text(f"2 {udid} {os.path.join(self.records, 'topic')}")
        out, acts = self.tidy()
        self.assertIn('tidy: kept simulator "PlusPlus topic": Booted, so a script is using it', out)
        self.assertNotIn('delete simulator "PlusPlus topic"', out)
        self.assertEqual(acts, [SWEEP])
        self.assertEqual(os.listdir(self.records), ["topic"])

    def test_a_device_list_that_fails_deletes_nothing_and_tidy_goes_on(self):
        self.simulator("topic", 2 * DAY)
        Path(self.fake, "fail-list").touch()
        out, acts = self.tidy()
        self.assertIn("tidy: could not list unused simulators; none deleted", out)
        self.assertEqual(acts, [SWEEP])
        self.assertEqual(os.listdir(self.records), ["topic"])

    def test_tidy_run_from_a_worktree_tidies_through_the_main_checkout(self):
        self.simulator("topic", 2 * DAY)
        self.simulator("runner", 2 * HOUR)
        out, acts = self.run_script("tidy.sh", checkout=self.worktree("runner"))
        self.assertIn('tidy: delete simulator "PlusPlus topic", unused for 48h', out)
        self.assertEqual(acts, ["simctl delete UDID-topic", SWEEP])
        self.assertEqual(os.listdir(self.records), ["runner"])

    def test_a_stale_simulator_s_extras_are_deleted_with_it_and_no_other_simulator(self):
        self.simulator("topic", 2 * DAY)
        self.extra("topic narrow")
        self.extra("topical")
        self.extra("person narrow")
        out, acts = self.tidy()
        self.assertIn('tidy: delete simulator "PlusPlus topic narrow", unused for 48h', out)
        self.assertEqual(acts, ["simctl delete UDID-topic", "simctl delete UDID-topic-narrow", SWEEP])
        self.assertEqual(os.listdir(self.records), [])

    def test_a_booted_extra_keeps_the_stale_simulator_and_is_shut_down_as_idle(self):
        self.simulator("topic", 2 * DAY)
        self.extra("topic narrow", state="Booted")
        out, acts = self.tidy()
        self.assertIn('tidy: kept simulator "PlusPlus topic narrow": Booted, so a script is using it', out)
        self.assertNotIn("delete simulator", out)
        self.assertEqual(acts, ["simctl shutdown UDID-topic-narrow", SWEEP])
        self.assertEqual(os.listdir(self.records), ["topic"])

    def test_a_removed_worktree_s_extras_go_with_its_simulator_booted_or_not(self):
        self.simulator("gone", HOUR, worktree=False)
        self.extra("gone watch", state="Booted")
        out, acts = self.tidy()
        self.assertEqual(acts, ["simctl delete UDID-gone", "simctl shutdown UDID-gone-watch",
                                "simctl delete UDID-gone-watch", SWEEP])
        self.assertEqual(os.listdir(self.records), [])

    def test_a_removed_worktree_s_extra_goes_though_its_own_simulator_already_has(self):
        Path(self.records, "gone").touch()
        self.extra("gone watch")
        out, acts = self.tidy()
        self.assertEqual(acts, ["simctl delete UDID-gone-watch", SWEEP])
        self.assertEqual(os.listdir(self.records), [])

    def test_a_worktree_whose_name_extends_another_s_keeps_its_simulator_and_extras(self):
        self.simulator("topic", 2 * DAY)
        self.simulator("topic two", 2 * HOUR, udid="UDID-topic-two")
        self.extra("topic two wide")
        out, acts = self.tidy()
        self.assertEqual(acts, ["simctl delete UDID-topic", SWEEP])
        self.assertEqual(os.listdir(self.records), ["topic two"])

    def test_an_extra_left_booted_and_idle_is_shut_down_and_a_used_one_is_not(self):
        self.simulator("idle", 2 * HOUR)
        self.extra("idle narrow", state="Booted")
        self.simulator("used", 60)
        self.extra("used narrow", state="Booted")
        out, acts = self.tidy()
        self.assertIn('tidy: shut down simulator "PlusPlus idle narrow", idle over 30m', out)
        self.assertEqual(acts, ["simctl shutdown UDID-idle-narrow", SWEEP])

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
        self.devices.append({"name": "PlusPlus agent-landed", "udid": "UDID-landed", "state": "Shutdown"})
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
        self.assertIn(f"tidy: git worktree remove {self.worktree('agent-landed')}\n"
                      'tidy: delete simulator "PlusPlus agent-landed"\n', out)
        self.assertNotIn("git branch -D", out)  # no merged PR holds its commit, so it stays
        self.assertNotIn("topic", out)
        self.assertNotIn("agent-fresh", out)
        self.assertNotIn("agent-detached", out)

    def test_a_worktree_folder_deleted_by_hand_is_pruned_and_tidy_finishes(self):
        self.simulator("by-hand", HOUR)
        self.simulator("held", HOUR)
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
        self.assertEqual(acts, ["simctl delete UDID-by-hand", SWEEP])  # it ran to the end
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

    def test_create_makes_an_extra_named_after_its_checkout_once(self):
        self.simulator("topic", 2 * HOUR)
        out, acts = self.run_script("sim.sh", "create", "narrow", "iPhone 13 mini", checkout=self.worktree("topic"))
        self.assertEqual(out, "PlusPlus topic narrow\n")
        self.assertEqual(acts, ["simctl create PlusPlus topic narrow iPhone 13 mini"])
        self.assertLess(time.time() - os.path.getmtime(os.path.join(self.records, "topic")), 60)
        self.extra("topic narrow")
        out, acts = self.run_script("sim.sh", "create", "narrow", "iPhone 13 mini", checkout=self.worktree("topic"))
        self.assertEqual((out, acts), ("PlusPlus topic narrow\n", []))

    def test_create_refuses_to_name_an_extra_after_a_simulator_that_is_not_the_checkout_s(self):
        self.simulator("topic", 2 * HOUR)
        out, acts = self.run_script("sim.sh", "create", "narrow", "iPhone 13 mini", checkout=self.worktree("topic"),
                                    status=64, PLUSPLUS_SIMULATOR="iPhone 17 Pro")
        self.assertIn("usage: scripts/sim.sh create", out)
        self.assertEqual(acts, [])

    def test_shutdown_shuts_down_the_checkout_s_booted_simulators_and_no_other(self):
        self.simulator("topic", 60, state="Booted")
        self.extra("topic narrow", state="Booted")
        self.extra("topic air")
        self.simulator("other", 60, state="Booted")
        out, acts = self.run_script("sim.sh", "shutdown", checkout=self.worktree("topic"))
        self.assertEqual(acts, ["simctl shutdown UDID-topic", "simctl shutdown UDID-topic-narrow"])
        self.assertIn('shut down "PlusPlus topic narrow"', out)

    def test_a_script_run_on_an_extra_counts_as_use_of_its_checkout_s_record(self):
        self.simulator("topic", 2 * HOUR)
        self.extra("topic narrow", state="Booted")
        record = os.path.join(self.records, "topic")
        self.run_script("sim.sh", "appearance", "dark", checkout=self.worktree("topic"),
                        PLUSPLUS_SIMULATOR="iPhone 17 Pro")
        self.assertGreater(time.time() - os.path.getmtime(record), HOUR)
        self.run_script("sim.sh", "appearance", "dark", checkout=self.worktree("topic"),
                        PLUSPLUS_SIMULATOR="PlusPlus topic narrow")
        self.assertLess(time.time() - os.path.getmtime(record), 60)


if __name__ == "__main__":
    unittest.main()
