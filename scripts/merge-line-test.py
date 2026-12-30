#!/usr/bin/env python3
"""scripts/merge-line.py against a stand-in `gh` that plays GitHub's side (auto-merge, "up to date",
a PR check that takes a while) from a state file, over real git worktrees: no network.

    python3 scripts/merge-line-test.py    # scripts/test.sh runs it

The stand-in counts time in requests: a PR check finishes RUN requests after it starts, at once
for a docs-only PR, and an armed PR that is up to date and green merges, which moves main and
leaves every other PR behind. Its log is what GitHub saw: each update, Xcode Cloud run, arming,
and merge.
"""
import json
import os
import shutil
import subprocess
import tempfile
import unittest
from pathlib import Path

LINE = Path(__file__).resolve().with_name("merge-line.py")
UNTENDED_POLLS = 3  # merge-line.py's
GIT_ENV = {"GIT_AUTHOR_NAME": "t", "GIT_AUTHOR_EMAIL": "t@example.com",
           "GIT_COMMITTER_NAME": "t", "GIT_COMMITTER_EMAIL": "t@example.com"}

FAKE_GH = r'''#!/usr/bin/env python3
import fcntl, json, os, subprocess, sys, time
from datetime import datetime, timezone
RUN = 3
path = os.environ["FAKE_GH_STATE"]
args = sys.argv[1:]

def git(*words):
    """In the test's origin, which GitHub's merges and updates write to as they would."""
    return subprocess.run(["git", "-C", os.environ["FAKE_GH_ORIGIN"], *words], check=True,
                          capture_output=True, text=True).stdout.split("\n")[0]

def commit(tree, *parents, message):
    sha = git("commit-tree", tree, *[w for p in parents for w in ("-p", p)], "-m", message)
    return sha

def iso(tick):
    return datetime.fromtimestamp(1_800_000_000 + tick, timezone.utc).strftime("%Y-%m-%dT%H:%M:%SZ")

def check(s, pr):
    c = pr["check"]
    done = not pr.get("stuck") and s["tick"] >= c["started"] + (1 if pr["docs"] else RUN)
    # A PR that fails, fails the runs this test starts; the one before it passed.
    return done, ("FAILURE" if pr["fails"] and c["started"] >= 0 else "SUCCESS") if done else ""

def status(s, pr):
    if pr["conflict"]:
        return "DIRTY"
    if pr["base"] < s["main"]:
        return "BEHIND"
    return "CLEAN" if check(s, pr) == (True, "SUCCESS") else "BLOCKED"

def merge(s, n, pr):
    squash = commit(git("rev-parse", pr["head"] + "^{tree}"), git("rev-parse", "main"), message=f"#{n}")
    git("update-ref", "refs/heads/main", squash)
    pr.update(state="MERGED", armed=None, merge=squash)
    s["main"] += 1
    s["log"].append(f"merge {n}")

def push(s, n, pr, sha):
    git("update-ref", f"refs/pull/{n}/head", sha)
    git("update-ref", f"refs/heads/{pr['branch']}", sha)
    pr["head"] = sha

def settle(s):
    armed = sorted((pr["armed"], int(n)) for n, pr in s["prs"].items() if pr["state"] == "OPEN" and pr["armed"] is not None)
    for _, n in armed:
        pr = s["prs"][str(n)]
        if status(s, pr) == "CLEAN":
            merge(s, n, pr)
            return settle(s)

def view(s, n, pr):
    done, conclusion = check(s, pr)
    rollup = [{"name": "PR check", "status": "COMPLETED" if done else "IN_PROGRESS", "conclusion": conclusion,
               "startedAt": iso(pr["check"]["started"]), "detailsUrl": f"https://ci.example/{n}"}]
    if pr.get("edited") and not done:
        # An edit cancelled the run and the new one's first job is going, or (at "bare") not yet
        # listed: its own "PR check" isn't there until that job ends.
        now = datetime.now(timezone.utc).strftime("%Y-%m-%dT%H:%M:%SZ")
        rollup = [{**rollup[0], "status": "COMPLETED", "conclusion": "CANCELLED", "workflowName": "PR check",
                   "startedAt": "2026-01-01T00:00:00Z", "completedAt": now if pr["edited"] == "bare" else "2026-01-01T00:05:00Z"}]
        if pr["edited"] == "job":
            rollup.append({"name": "Route", "workflowName": "PR check", "status": "IN_PROGRESS", "conclusion": "",
                           "startedAt": "2026-01-01T00:05:03Z"})
    if pr.get("superseded"):  # the run a push cancelled stays listed beside the one replacing it
        rollup.append({**rollup[0], "status": "COMPLETED", "conclusion": "CANCELLED",
                       "startedAt": iso(pr["check"]["started"] - 1)})
    return {"number": int(n), "headRefName": pr["branch"], "headRefOid": pr["head"], "isDraft": pr.get("draft", False),
            "mergeStateStatus": status(s, pr), "statusCheckRollup": rollup,
            "autoMergeRequest": {"enabledAt": iso(pr["armed"] // 1000 * 1000 if s.get("coarse") else pr["armed"])}
            if pr["armed"] is not None else None}

def answer(s):
    s["tick"] += 1
    s["calls"].append(" ".join(args))
    later = s.get("push_at")  # a session pushing to the PR partway through
    if later and s["tick"] >= later["tick"]:
        push(s, later["n"], s["prs"][later["n"]], later["sha"])
        del s["push_at"]
    settle(s)
    if args[:2] == ["api", "graphql"]:
        return 0, json.dumps({"data": {"rateLimit": {"resetAt": "2026-12-23T07:00:00Z"}}})
    if s.get("spent"):
        return 1, "GraphQL: API rate limit exceeded for user ID 1."
    group, n = args[:2], args[2] if len(args) > 2 else ""
    pr = s["prs"].get(n)
    if group == ["pr", "list"] and "--head" in args:
        branch = args[args.index("--head") + 1]
        return 0, json.dumps([{"number": int(k)} for k, p in s["prs"].items() if p["branch"] == branch])
    if group == ["pr", "list"]:
        return 0, json.dumps([view(s, k, p) for k, p in sorted(s["prs"].items()) if p["state"] == "OPEN"])
    if group == ["pr", "view"]:
        return 0, json.dumps({"state": pr["state"], "autoMergeRequest": {} if pr["armed"] is None else {"enabledAt": iso(0)}, "mergeCommit": {"oid": pr["merge"]} if pr["merge"] else None})
    if group == ["pr", "merge"] and "--disable-auto" in args:
        if s.pop("disarm_race", None):  # another session turned it off since this one read the line
            pr["armed"] = None
        if pr["armed"] is None:
            return 1, "GraphQL: Can't disable auto-merge for this pull request."
        pr["armed"] = None
        s["log"].append(f"disarm {n}")
        return 0, ""
    if group == ["pr", "merge"]:
        if args[args.index("--match-head-commit") + 1] != pr["head"]:
            return 1, "GraphQL: Head branch was modified. Review and try the merge again."
        s["log"].append(f"arm {n}")
        if status(s, pr) == "CLEAN":
            merge(s, n, pr)
        else:
            pr["armed"] = s["tick"]
        return 0, ""
    if group == ["pr", "update-branch"]:
        if pr["conflict"]:
            return 1, "merge conflict between base and head"
        main = git("rev-parse", "main")
        push(s, n, pr, commit(git("merge-tree", "--write-tree", pr["head"], main), pr["head"], main, message="Merge main"))
        pr.update(base=s["main"], check={"started": s["tick"]})
        s["log"].append(f"update {n}")
        if not pr["docs"]:
            s["log"].append(f"run {n}")
        return 0, ""
    return 1, f"stand-in gh can't answer: {' '.join(args)}"

def locked(change):
    with open(path + ".lock", "w") as lock:
        fcntl.flock(lock, fcntl.LOCK_EX)
        s = json.load(open(path))
        result = change(s)
        json.dump(s, open(path, "w"))
        return result

def run(s):
    code, out = answer(s)
    # The first `barrier` reads of the line all answer before any of them returns, and so do the
    # first `barrier` armings: two sessions starting at once both read the line before either
    # arms, and both arm within the second merge-line.py's settle covers.
    kind = ("list" if args[:2] == ["pr", "list"] and "--head" not in args else
            "arm" if args[:2] == ["pr", "merge"] and "--auto" in args else None)
    join = kind is not None and s["arrived"][kind] < s["barrier"]
    if join:
        s["arrived"][kind] += 1
    return code, out, kind if join else None

code, out, kind = locked(run)
deadline = time.monotonic() + 120  # generous: load averages pass 100 on this Mac
while kind and locked(lambda s: s["arrived"][kind] < s["barrier"]) and time.monotonic() < deadline:
    time.sleep(0.01)
print(out, file=sys.stderr if code else sys.stdout)
sys.exit(code)
'''


class Line(unittest.TestCase):
    def setUp(self):
        self.root = Path(tempfile.mkdtemp())
        self.addCleanup(shutil.rmtree, self.root, True)
        (self.root / "bin").mkdir()
        (self.root / "bin" / "gh").write_text(FAKE_GH)
        (self.root / "bin" / "gh").chmod(0o755)
        self.state = self.root / "state.json"
        self.env = {**os.environ, **GIT_ENV, "PATH": f"{self.root / 'bin'}:{os.environ['PATH']}",
                    "FAKE_GH_STATE": str(self.state), "FAKE_GH_ORIGIN": str(self.root / "origin.git"),
                    "MERGE_LINE_POLL_SECONDS": "0", "MERGE_LINE_SETTLE_SECONDS": "0",
                    # Polls are instant here, so a live holder is told apart from a dead one by time.
                    "MERGE_LINE_UNTENDED_SECONDS": "600"}
        self.origin = self.root / "origin.git"
        self.checkout = self.root / "checkout"
        subprocess.run(["git", "init", "-q", "--bare", "-b", "main", str(self.origin)], check=True)
        self.git(self.root, "clone", "-q", str(self.origin), str(self.checkout))
        self.git(self.checkout, "commit", "-q", "--allow-empty", "-m", "base")
        self.git(self.checkout, "push", "-q", "origin", "HEAD:main")
        self.prs = {}

    def git(self, cwd, *args):
        return subprocess.run(["git", *args], cwd=cwd, env=self.env, check=True, capture_output=True,
                              text=True).stdout.strip()

    def add_pr(self, n, docs=False, **fields):
        """PR n on branch b<n>, checked out in worktree w<n>: behind main, its last run green."""
        tree = self.root / f"w{n}"
        self.git(self.checkout, "worktree", "add", "-q", "-b", f"b{n}", str(tree), "origin/main")
        self.git(tree, "commit", "-q", "--allow-empty", "-m", f"change {n}")
        self.git(tree, "push", "-q", "origin", f"HEAD:refs/heads/b{n}", f"HEAD:refs/pull/{n}/head")
        self.prs[str(n)] = {"branch": f"b{n}", "head": self.git(tree, "rev-parse", "HEAD"), "base": 0, "docs": docs,
                            "fails": False, "conflict": False, "state": "OPEN", "armed": None, "merge": None,
                            "check": {"started": -100}, **fields}
        return tree

    def write_state(self, **fields):
        self.state.write_text(json.dumps({"tick": 0, "main": 1, "prs": self.prs, "log": [], "calls": [],
                                          "barrier": 0, "arrived": {"list": 0, "arm": 0}, **fields}))

    def read_state(self):
        return json.loads(self.state.read_text())

    def land(self, cwd, *args, **env):
        process = subprocess.Popen(["python3", "-I", str(LINE), "land", *args], cwd=cwd, env={**self.env, **env},
                                   stdout=subprocess.PIPE, stderr=subprocess.PIPE, text=True)
        self.addCleanup(lambda: process.poll() is None and process.kill())
        return process

    def wait(self, *processes):
        """Each run's (exit, stdout, stderr); one still running after the time limit is killed, with
        the rest, so a hung run fails the test instead of outliving it."""
        try:
            outputs = [p.communicate(timeout=240) for p in processes]
        except subprocess.TimeoutExpired:
            for p in processes:
                p.kill()
                p.communicate()
            raise
        return [(p.returncode, out, err) for p, (out, err) in zip(processes, outputs)]

    def events(self, *kinds):
        return [e for e in self.read_state()["log"] if e.split()[0] in kinds]

    def test_two_sessions_starting_at_once_land_in_order_with_one_update_and_one_run_each(self):
        one, two = self.add_pr(1), self.add_pr(2)
        # Both read the line before either arms, and both arm within the same second.
        self.write_state(barrier=2, coarse=True)
        results = self.wait(self.land(two), self.land(one))
        self.assertEqual([r[0] for r in results], [0, 0], results)
        # Both took the turn; the tie went to the lower number, and #2 gave it back.
        claims = self.events("arm", "disarm")
        self.assertEqual((sorted(claims[:2]), claims[2]), (["arm 1", "arm 2"], "disarm 2"))
        self.assertEqual(self.events("update", "merge"), ["update 1", "merge 1", "update 2", "merge 2"])
        self.assertEqual(self.events("run"), ["run 1", "run 2"])
        state = self.read_state()
        self.assertIn(f"merged #2 as {state['prs']['2']['merge']}", results[0][1])
        self.assertIn(f"merged #1 as {state['prs']['1']['merge']}", results[1][1])

    def test_the_pr_armed_first_holds_the_turn_whatever_its_number(self):
        one, two = self.add_pr(1), self.add_pr(2)
        self.prs["2"]["armed"] = -5  # armed before this run, by a session that is still watching it
        self.write_state()
        results = self.wait(self.land(one), self.land(two))
        self.assertEqual([r[0] for r in results], [0, 0], results)
        self.assertEqual(self.events("update", "merge"), ["update 2", "merge 2", "update 1", "merge 1"])

    def test_a_pr_whose_check_fails_leaves_the_line_and_the_next_one_lands(self):
        one, two = self.add_pr(1, fails=True), self.add_pr(2)
        self.write_state(barrier=2, coarse=True)
        (failed, out, _), (merged, out2, err2) = self.wait(self.land(one), self.land(two))
        self.assertEqual((failed, merged), (2, 0), out2 + err2 + str(self.read_state()["log"]))
        self.assertIn("left: #1 left the line, auto-merge off: its PR check ended failure (https://ci.example/1)", out)
        state = self.read_state()
        self.assertEqual((state["prs"]["1"]["state"], state["prs"]["1"]["armed"]), ("OPEN", None))
        self.assertEqual(self.events("update", "merge"), ["update 1", "update 2", "merge 2"])
        log = self.read_state()["log"]
        self.assertLess(log.index("disarm 1"), log.index("update 2"))

    def test_a_cancelled_check_a_newer_run_replaced_keeps_the_pr_in_line(self):
        one = self.add_pr(1, superseded=True)
        self.write_state()
        (code, out, err), = self.wait(self.land(one))
        self.assertEqual(code, 0, out + err)
        self.assertEqual(self.events("update", "merge"), ["update 1", "merge 1"])

    def test_a_check_an_edit_cancelled_keeps_the_pr_in_line_until_its_new_run_is_listed(self):
        for edited in ("job", "bare"):
            with self.subTest(edited):
                self.setUp()
                one = self.add_pr(1, base=1, armed=0, check={"started": 0}, edited=edited)
                two = self.add_pr(2)
                self.write_state()
                # Neither its own landing nor one waiting behind it takes #1 out of the line.
                results = self.wait(self.land(one), self.land(two))
                self.assertEqual([r[0] for r in results], [0, 0], results)
                self.assertEqual(self.events("disarm", "merge"), ["merge 1", "merge 2"])

    def test_a_check_cancelled_with_no_new_run_leaves_the_line(self):
        one = self.add_pr(1, base=1, stuck=True, edited="alone")
        self.write_state()
        (code, out, err), = self.wait(self.land(one))
        self.assertEqual(code, 2, out + err)
        self.assertIn("its PR check ended cancelled", out)

    def test_auto_merge_another_session_turned_off_first_is_no_error(self):
        self.add_pr(1, base=1, armed=0, conflict=True)
        two = self.add_pr(2)
        self.write_state(disarm_race=True)
        (code, out, err), = self.wait(self.land(two))
        self.assertEqual(code, 0, out + err)
        self.assertEqual(self.events("update", "merge"), ["update 2", "merge 2"])

    def test_a_docs_only_pr_waits_for_the_running_pr_rather_than_sending_it_back(self):
        self.add_pr(1, base=1, armed=0, check={"started": 0})  # updated and running, its session elsewhere
        docs = self.add_pr(2, docs=True)
        self.write_state()
        (code, out, err), = self.wait(self.land(docs))
        self.assertEqual(code, 0, out + err)
        self.assertEqual(self.events("update", "merge"), ["merge 1", "update 2", "merge 2"])
        self.assertEqual(self.events("run"), [])

    def test_a_pr_waiting_its_turn_stays_unarmed_and_asks_to_be_run_again(self):
        self.add_pr(1, base=1, armed=0, stuck=True)
        two = self.add_pr(2)
        self.write_state()
        (code, out, _), = self.wait(self.land(two, "--minutes", "0"))
        self.assertEqual(code, 3)
        self.assertIn("waits: #2 waits behind #1, armed", out)
        self.assertIn(": run this again", out)
        self.assertEqual(self.events("arm", "update", "disarm"), [])

    def test_a_holder_nobody_updates_is_disarmed_and_named_and_the_next_pr_lands(self):
        self.add_pr(1, armed=0)  # armed, behind main, and its session gone
        two = self.add_pr(2)
        self.write_state()
        (code, out, err), = self.wait(self.land(two, MERGE_LINE_UNTENDED_SECONDS="0"))
        self.assertEqual(code, 0, out + err)
        self.assertIn("#1 auto-merge off, freeing the line: behind main and not updated", out)
        self.assertEqual(self.events("disarm", "update", "merge"), ["disarm 1", "update 2", "merge 2"])

    def test_a_holder_behind_main_for_less_than_the_untended_time_is_left_alone(self):
        self.add_pr(1, armed=0)  # behind main, as a live holder is until its next poll updates it
        two = self.add_pr(2)
        self.write_state()
        # Many polls, all inside the 600 s a live holder gets.
        (code, out, _), = self.wait(self.land(two, "--minutes", "0.02"))
        self.assertEqual(code, 3, out)
        self.assertGreater(len(self.read_state()["calls"]), UNTENDED_POLLS)
        self.assertEqual(self.events("disarm"), [])

    def test_a_branch_with_commits_not_yet_pushed_in_another_worktree_is_refused_naming_it(self):
        one = self.add_pr(1)
        self.git(one, "commit", "-q", "--allow-empty", "-m", "still building")
        self.write_state()
        (code, out, _), = self.wait(self.land(self.checkout, "1"))
        self.assertEqual(code, 2)
        self.assertIn("refused: #1's branch is checked out in", out)
        self.assertIn("w1 with 1 commit not yet pushed", out)
        self.assertEqual(self.events("arm"), [])

    def push(self, tree, **fields):
        """Pushes the worktree's branch as PR 1's head, and gives the stand-in that head."""
        self.git(tree, "push", "-q", "origin", "+HEAD:refs/pull/1/head", "+HEAD:b1")
        self.prs["1"].update(head=self.git(tree, "rev-parse", "HEAD"), **fields)
        self.write_state()

    def test_a_head_with_more_than_updates_from_main_after_the_one_checked_is_refused(self):
        one = self.add_pr(1, base=1)
        checked = self.prs["1"]["head"]
        # main moves, and the branch takes it in: a merge of main is no change to what was checked.
        (self.checkout / "main.txt").write_text("main\n")
        self.git(self.checkout, "add", "main.txt")
        self.git(self.checkout, "commit", "-q", "-m", "on main")
        self.git(self.checkout, "push", "-q", "origin", "HEAD:main")
        self.git(one, "fetch", "-q", "origin", "main")
        self.git(one, "merge", "-q", "--no-edit", "origin/main")
        self.push(one)
        (code, out, err), = self.wait(self.land(one, "--head", checked))
        self.assertEqual(code, 0, out + err)
        # A merge of main that also changes a file is more than an update, and an armed PR
        # refused is disarmed.
        self.git(one, "reset", "-q", "--hard", checked)
        self.git(one, "merge", "-q", "--no-commit", "origin/main")
        (one / "main.txt").write_text("edited in the merge\n")
        self.git(one, "commit", "-qam", "Merge main")
        self.push(one, armed=0, stuck=True)
        (code, out, _), = self.wait(self.land(one, "--head", checked, "--minutes", "0"))
        self.assertEqual(code, 2)
        self.assertIn("adds more than updates from main", out)
        self.assertEqual(self.events("disarm"), ["disarm 1"])
        self.git(one, "reset", "-q", "--hard", checked)
        self.git(one, "commit", "-q", "--allow-empty", "-m", "pushed after the check")
        self.push(one)
        (code, out, _), = self.wait(self.land(one, "--head", checked))
        self.assertEqual(code, 2)
        self.assertIn("adds more than updates from main", out)
        self.assertEqual(self.events("arm"), [])

    def test_a_hand_armed_pr_that_cannot_merge_is_disarmed_and_named(self):
        for fields, why in (({"conflict": True}, "it conflicts with main"),
                            ({"fails": True, "check": {"started": 0}}, "its PR check ended failure")):
            with self.subTest(why):
                self.setUp()
                self.add_pr(1, base=1, armed=0, **fields)  # armed with plain gh pr merge --auto
                two = self.add_pr(2)
                self.write_state()
                (code, out, err), = self.wait(self.land(two))
                self.assertEqual(code, 0, out + err)
                self.assertIn(f"#1 auto-merge off, freeing the line: {why}", out)
                self.assertEqual(self.events("disarm", "update", "merge"), ["disarm 1", "update 2", "merge 2"])

    def test_a_head_that_moves_while_in_line_is_checked_again(self):
        # The line's own update from main moves the head, and passes the check.
        one = self.add_pr(1)
        checked = self.prs["1"]["head"]
        self.write_state()
        (code, out, err), = self.wait(self.land(one, "--head", checked))
        self.assertEqual((code, self.events("update", "merge")), (0, ["update 1", "merge 1"]), out + err)
        # A push partway through doesn't: the PR leaves the line, auto-merge off.
        self.setUp()
        one = self.add_pr(1, base=1, stuck=True)
        checked = self.prs["1"]["head"]
        # Another session's commit, which no worktree here has checked out.
        pushed = self.git(one, "commit-tree", "HEAD^{tree}", "-p", "HEAD", "-m", "pushed while in line")
        self.git(one, "push", "-q", "origin", f"{pushed}:refs/heads/side")
        self.write_state(push_at={"tick": 6, "n": "1", "sha": pushed})
        (code, out, _), = self.wait(self.land(one, "--head", checked, "--minutes", "0.2"))
        self.assertEqual(code, 2, out)
        self.assertIn("left: #1 left the line, auto-merge off: its head moved to", out)
        self.assertEqual(self.read_state()["prs"]["1"]["armed"], None)

    def test_a_spent_quota_says_when_it_resets_and_tries_nothing_more(self):
        one = self.add_pr(1)
        self.write_state(spent=True)
        (code, _, err), = self.wait(self.land(one))
        self.assertEqual(code, 1)
        self.assertIn("quota is spent until", err)
        self.assertEqual(len(self.read_state()["calls"]), 2)  # the list, then the free reset time



class Usage(unittest.TestCase):
    def test_bare_or_a_bad_argument_prints_usage_with_the_cost(self):
        for args in ([], ["land", "--minutes", "soon"], ["land", "7", "8"]):
            result = subprocess.run(["python3", "-I", str(LINE), *args], capture_output=True, text=True)
            self.assertEqual(result.returncode, 64, args)
            self.assertIn("scripts/merge-line.py land", result.stderr)
            self.assertIn("costs about 26 GitHub requests", result.stderr)


if __name__ == "__main__":
    unittest.main()
