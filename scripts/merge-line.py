#!/usr/bin/env python3
"""Lands PRs on main one at a time, whichever sessions are merging, so each runs Xcode Cloud once.

    scripts/merge-line.py land [<pr>] [--head <sha>] [--minutes <n>]   # this branch's PR, or <pr>
    scripts/merge-line.py show                                         # who holds the turn, who waits

main takes a PR only when it is up to date and green, so a PR updated while another is landing
runs for nothing once that one merges. The PRs armed to merge (auto-merge on) are the line, read
from GitHub each time, so sessions share no file. The turn is the armed PR's whose auto-merge was
turned on first (GitHub's `enabledAt`; the lower number on a tie). A PR waits unarmed while
another holds the turn, so it can't merge past it. With nobody holding it, it arms, waits five
seconds, reads the line again, and keeps the turn only if it was first: two sessions starting at
once both arm, both read the same two times, and the later one turns its auto-merge off and
waits. Holding the turn, it updates its branch from main when behind and waits for GitHub to
merge it. A docs-only PR, which starts no Xcode Cloud run, waits its turn too: merged past the
one running, it sends that one back for another run.

A waiting `land` frees the line of armed PRs nobody tends, turning their auto-merge off and
naming each: one that can't merge as it stands (a draft, a conflict, a failed PR check), and the
one holding the turn when it is behind main, its head unchanged, on three polls in a row two
minutes or more apart, since a holder's own `land` updates it on its next poll.

`land` refuses a draft, a PR from a fork, a PR whose branch a worktree has checked out with
commits not yet pushed or uncommitted changes (naming the worktree), and, with --head, a PR whose
head is anything but <sha> plus updates from main, at the start and whenever the head moves,
turning its auto-merge off if it was on. It leaves the line the same way, saying why, when the
PR's newest "PR check" fails, the PR is closed, or it conflicts with main. It waits --minutes
(default 9: run it with Bash's 600000 ms timeout) and then exits 3; running it again picks up
from GitHub's state. Its last line starts with what happened: merged, waits, holds, left, or
refused.

Exit codes: 0 merged, 2 left the line or refused, 3 still in line (run it again), 1 an error or
GitHub's quota spent (it says until when; wait, never retry at once), 64 usage.

Cost: it reads the open PRs once a minute while it waits, behind another PR or for its own run,
and about six requests more arm it, update it, and read the merge: a landing whose run takes
20 minutes, with nobody ahead, costs about 26 GitHub requests, each a point or two of the
5,000-an-hour GraphQL quota every session shares. The last line counts them. `show` is one.
"""
import json
import os
import re
import subprocess
import sys
import time
from datetime import datetime, timezone

POLL = float(os.environ.get("MERGE_LINE_POLL_SECONDS", "60"))  # a test sets it to 0
# enabledAt has whole seconds, so two PRs armed in one second tie, and the tie goes to the lower
# number, which may be the one armed second. Waiting this long after arming, before reading the
# line again, lets every arming in that second show, so both sessions read the same tie.
SETTLE = float(os.environ.get("MERGE_LINE_SETTLE_SECONDS", "5"))  # a test sets it to 0
UNTENDED_POLLS = 3  # polls in a row that see the turn's holder behind main with its head unchanged
# ...spanning at least this long, so a live holder's own next poll has come and gone.
UNTENDED = float(os.environ.get("MERGE_LINE_UNTENDED_SECONDS", str(2 * POLL)))
REPLACED = 120  # seconds a cancelled PR check is given for the run replacing it to be listed
FIELDS = "number,headRefName,headRefOid,isCrossRepository,isDraft,mergeStateStatus,autoMergeRequest,statusCheckRollup"
# Of the newest run only, so CANCELLED counts: a push cancels the run it replaces, and the newer
# run is the newest.
FAILED = {"FAILURE", "CANCELLED", "TIMED_OUT", "ACTION_REQUIRED", "STARTUP_FAILURE"}
USAGE = __doc__.strip()


class Spent(Exception):
    """GitHub refused a request for the quota."""


class Done(Exception):
    """The landing is over: the line to print and the exit code."""

    def __init__(self, line, code):
        super().__init__(line)
        self.line, self.code = line, code


class GitHub:
    def __init__(self):
        self.requests = 0

    def run(self, *args):
        self.requests += 1
        result = subprocess.run(["gh", *args], capture_output=True, text=True)
        if result.returncode:
            error = result.stderr.strip() or result.stdout.strip()
            if re.search(r"rate limit", error, re.I):
                raise Spent(error)
            raise RuntimeError(f"gh {' '.join(args)}: {error}")
        return result.stdout

    def open_prs(self):
        prs = json.loads(self.run("pr", "list", "--state", "open", "--limit", "100", "--json", FIELDS))
        return [p for p in prs if not p.get("isCrossRepository")]

    def disarm(self, n):
        """Turns PR n's auto-merge off. gh fails when there is none to turn off, as when another
        session turned it off first, so a failure counts only while it is still on."""
        try:
            self.run("pr", "merge", str(n), "--disable-auto")
        except RuntimeError:
            pr = json.loads(self.run("pr", "view", str(n), "--json", "state,autoMergeRequest"))
            if pr["state"] == "OPEN" and pr["autoMergeRequest"]:
                raise


def git(*args, cwd=None, check=True):
    result = subprocess.run(["git", *args], cwd=cwd, capture_output=True, text=True)
    if check and result.returncode:
        raise RuntimeError(f"git {' '.join(args)}: {result.stderr.strip()}")
    return result.stdout.strip() if result.returncode == 0 else None


def parse(stamp):
    return datetime.fromisoformat(stamp.replace("Z", "+00:00"))  # Python 3.9 reads no "Z"


def pr_check(pr):
    """The newest "PR check" on the PR's head, else None. An edit to the PR cancels the run it
    replaces, and that cancelled run stays listed. The new run's own "PR check" is listed only
    once its first jobs end, so until then a cancelled one counts as None: while a job of the
    workflow has started since, or for REPLACED seconds, before any has."""
    rollup = pr.get("statusCheckRollup") or []
    newest = max((c for c in rollup if c.get("name") == "PR check"), key=lambda c: c.get("startedAt") or "", default=None)
    if newest and newest.get("conclusion") == "CANCELLED":
        started = newest.get("startedAt") or ""
        if any(c.get("workflowName") == "PR check" and (c.get("startedAt") or "") > started for c in rollup):
            return None
        ended = newest.get("completedAt")
        if ended and (datetime.now(timezone.utc) - parse(ended)).total_seconds() < REPLACED:
            return None
    return newest


def stuck(pr):
    """Why the PR can't merge as it is, else None."""
    check = pr_check(pr)
    if pr["isDraft"]:
        return "it is a draft. Mark it ready and run this again."
    if check and check.get("conclusion") in FAILED:
        return f"its PR check ended {check['conclusion'].lower()} ({check.get('detailsUrl')}). Fix it, push, and run this again."
    if pr["mergeStateStatus"] == "DIRTY":
        return "it conflicts with main. Merge origin/main into the branch, push, and run this again."
    return None


def line(prs):
    """The armed PRs that can merge, in turn order: the first holds the turn."""
    armed = [p for p in prs if p.get("autoMergeRequest") and not stuck(p)]
    return sorted(armed, key=lambda p: (p["autoMergeRequest"]["enabledAt"], p["number"]))


def since(stamp):
    minutes = int((datetime.now(timezone.utc) - parse(stamp)).total_seconds() // 60)
    return f"{minutes} min ago" if minutes < 120 else f"{minutes // 60} h ago"


def worktrees():
    """(path, branch) of every worktree of this repository whose folder is still there."""
    found, path = [], None
    for entry in git("worktree", "list", "--porcelain").splitlines():
        if entry.startswith("worktree "):
            path = entry.split(" ", 1)[1]
        elif entry.startswith("branch refs/heads/") and os.path.isdir(path):
            found.append((path, entry.split("refs/heads/", 1)[1]))
    return found


def pushed_head(n):
    """The PR's head as git fetches it, so a worktree's commits can be compared with it. Into a
    ref of its own, since FETCH_HEAD is whatever this checkout's last fetch wrote."""
    ref = f"refs/merge-line/{n}"
    git("fetch", "--quiet", "origin", f"+refs/pull/{n}/head:{ref}")
    return git("rev-parse", ref)


def refuse(github, pr, why):
    """Refuses the PR, turning its auto-merge off first if it was on."""
    if pr.get("autoMergeRequest"):
        github.disarm(pr["number"])
    raise Done(f"refused: {why}", 2)


def check_worktrees(github, pr, head):
    """Refuses when a worktree on the PR's branch holds work the PR doesn't."""
    for path, branch in worktrees():
        if branch != pr["headRefName"]:
            continue
        ahead = git("rev-list", "--count", f"{head}..HEAD", cwd=path)
        dirty = git("status", "--porcelain", "--untracked-files=no", cwd=path)
        held = ([f"{ahead} commit{'s' * (ahead != '1')} not yet pushed"] if ahead != "0" else []) + (
            ["uncommitted changes"] if dirty else [])
        if held:
            refuse(github, pr, f"#{pr['number']}'s branch is checked out in {path} with {' and '.join(held)}: "
                               "land it once that work is pushed or set aside.")


def only_updates(head, given):
    """Whether `head` is `given`, or `given` with only clean merges of main after it: each a merge
    whose second parent is on main and whose tree is the one git's own merge makes."""
    commit, fetched = head, False
    for _ in range(100):
        if commit.startswith(given):
            return True
        if not fetched:
            git("fetch", "--quiet", "origin", "main")
            fetched = True
        parents = git("rev-list", "--parents", "-n", "1", commit).split()[1:]
        if len(parents) != 2 or git("merge-base", "--is-ancestor", parents[1], "origin/main", check=False) is None:
            return False
        merged = git("merge-tree", "--write-tree", *parents, check=False)
        if not merged or merged.splitlines()[0] != git("rev-parse", f"{commit}^{{tree}}"):
            return False
        commit = parents[0]
    return False


def check_head(github, pr, head, given):
    if not only_updates(head, given):
        refuse(github, pr, f"#{pr['number']}'s head is {head[:9]}, which adds more than updates from main "
                           f"to {given[:9]}: check the PR again and land its new head.")


def finished(github, n):
    """The line for a PR no longer open."""
    pr = json.loads(github.run("pr", "view", str(n), "--json", "state,mergeCommit"))
    if pr["state"] == "MERGED":
        raise Done(f"merged #{n} as {pr['mergeCommit']['oid']} ({github.requests} GitHub requests)", 0)
    raise Done(f"left: #{n} was closed.", 2)


def leave(github, pr, why):
    """Turns the PR's auto-merge off, so the next PR's turn comes, and says why."""
    if pr.get("autoMergeRequest"):
        github.disarm(pr["number"])
    raise Done(f"left: #{pr['number']} left the line, auto-merge off: {why}", 2)


def turn(github, mine):
    """One step of the PR holding the turn: updates it from main when behind. Returns what it
    waits for."""
    n = mine["number"]
    if mine["mergeStateStatus"] == "BEHIND":
        try:
            github.run("pr", "update-branch", str(n))
        except RuntimeError as error:
            leave(github, mine, f"updating it from main failed ({error}). Merge origin/main into the branch, "
                                "push, and run this again.")
        print(f"#{n} holds the turn: updated from main")
        return "its PR check on the update"
    check = pr_check(mine)
    return "its PR check" if not check or check.get("status") != "COMPLETED" else "GitHub to merge it"


def own_pr(github, prs):
    """This branch's open PR, else the line for its last one."""
    branch = git("branch", "--show-current")
    if not branch:
        raise Done("refused: a detached HEAD has no PR: land from the PR's branch, or name the PR.", 2)
    mine = next((p for p in prs if p["headRefName"] == branch), None)
    if mine:
        return mine
    found = json.loads(github.run("pr", "list", "--head", branch, "--state", "all", "--json", "number"))
    if not found:
        raise Done(f"refused: no PR from {branch}: open one with /pr first.", 2)
    n = found[0]["number"]
    if git("merge-base", "--is-ancestor", "HEAD", pushed_head(n), check=False) is None:
        raise Done(f"refused: {branch} has commits #{n} doesn't: open a PR for them with /pr.", 2)
    finished(github, n)


def free_stuck(github, prs, number):
    """Turns auto-merge off on every other armed PR that can't merge as it stands."""
    for pr in prs:
        why = pr["number"] != number and pr.get("autoMergeRequest") and stuck(pr)
        if why:
            github.disarm(pr["number"])
            pr["autoMergeRequest"] = None
            print(f"#{pr['number']} auto-merge off, freeing the line: {why.split('. ')[0]}")


def untended(github, first, behind):
    """What a waiting `land` has seen of the PR holding the turn: (number, head, polls, since)
    while it is behind main with its head unchanged, else None. Turns its auto-merge off once that
    has held UNTENDED_POLLS polls and UNTENDED seconds, since its own `land` would have updated it."""
    if first["mergeStateStatus"] != "BEHIND":
        return None
    key = (first["number"], first.get("headRefOid"))
    if not behind or behind[:2] != key:
        return (*key, 1, time.monotonic())
    polls, start = behind[2] + 1, behind[3]
    if polls >= UNTENDED_POLLS and time.monotonic() - start >= UNTENDED:
        github.disarm(first["number"])
        print(f"#{first['number']} auto-merge off, freeing the line: behind main and not updated "
              f"for {int(time.monotonic() - start)} s, so no session is landing it")
        return None
    return (*key, polls, start)


def land(github, number, given, minutes):
    deadline = time.monotonic() + minutes * 60
    prs = github.open_prs()
    mine = own_pr(github, prs) if number is None else next((p for p in prs if p["number"] == number), None)
    if not mine:
        finished(github, number)
    number = mine["number"]
    if mine["isDraft"]:
        refuse(github, mine, f"#{number} is a draft. Mark it ready, then land it.")
    head = pushed_head(number)
    check_worktrees(github, mine, head)
    if given:
        check_head(github, mine, head, given)
    accepted, behind = head, None
    while True:
        why = stuck(mine)
        if why:
            leave(github, mine, why)
        if given and mine.get("headRefOid", accepted) != accepted:
            # The head moved: this run's update from main, or a push since the check.
            moved = pushed_head(number)
            if moved == mine["headRefOid"]:  # else git's copy lags GitHub's; the next poll looks again
                if not only_updates(moved, given):
                    leave(github, mine, f"its head moved to {moved[:9]}, which adds more than updates from main "
                                        f"to {given[:9]}. Check the PR again and land its new head.")
                accepted = moved
        free_stuck(github, prs, number)
        order = line(prs)
        if not order:
            # Nobody's turn: take it, then read the line again in case another session took it too.
            # The head is read again, since an update from main this run made moves it.
            head = pushed_head(number)
            if given:
                check_head(github, mine, head, given)
            github.run("pr", "merge", str(number), "--auto", "--squash", "--match-head-commit", head)
            print(f"#{number} armed")
            time.sleep(SETTLE)
        else:
            first = order[0]
            if first["number"] == number:
                waiting = f"holds: #{number} holds the turn, waiting for {turn(github, mine)}"
            else:
                if mine.get("autoMergeRequest"):
                    # Armed after the PR holding the turn, so it gives the turn back.
                    github.disarm(number)
                    print(f"#{number} waits: #{first['number']} was armed first")
                behind = untended(github, first, behind)
                waiting = (f"waits: #{number} waits behind #{first['number']}, armed "
                           f"{since(first['autoMergeRequest']['enabledAt'])}")
            # Exits before a poll that would end past the deadline, so the call fits its timeout.
            if time.monotonic() + POLL >= deadline:
                raise Done(f"{waiting}: run this again ({github.requests} GitHub requests).", 3)
            time.sleep(POLL)
        prs = github.open_prs()
        mine = next((p for p in prs if p["number"] == number), None)
        if not mine:
            finished(github, number)


def show(github):
    order = line(github.open_prs())
    if not order:
        print("No PR holds the turn: the next `land` takes it.")
    for place, pr in enumerate(order):
        check = pr_check(pr) or {}
        state = (check.get("conclusion") or check.get("status") or "not started").lower()
        role = "holds the turn" if place == 0 else "waits"
        print(f"#{pr['number']} {role}, armed {since(pr['autoMergeRequest']['enabledAt'])}: "
              f"{pr['mergeStateStatus'].lower()}, PR check {state} ({pr['headRefName']})")


def reset_time(github):
    """When the GraphQL quota resets, in local time; asking costs nothing."""
    try:
        reply = json.loads(github.run("api", "graphql", "-f", "query={rateLimit{resetAt}}"))
        return parse(reply["data"]["rateLimit"]["resetAt"]).astimezone().strftime("%H:%M %Z")
    except (RuntimeError, Spent, KeyError, ValueError):
        return None


def arguments(args):
    """(number, given, minutes) from land's arguments, else None."""
    number, given, minutes = None, None, 9.0
    while args:
        word = args.pop(0)
        if word == "--head" and args:
            given = args.pop(0)
        elif word == "--minutes" and args and re.fullmatch(r"\d+(\.\d+)?", args[0]):
            minutes = float(args.pop(0))
        elif word.isdigit() and number is None:
            number = int(word)
        else:
            return None
    return number, given, minutes


def main(argv):
    parsed = arguments(argv[1:]) if argv[:1] == ["land"] else None
    if argv != ["show"] and parsed is None:
        print(USAGE, file=sys.stderr)
        return 64
    github = GitHub()
    try:
        if parsed is None:
            show(github)
        else:
            land(github, *parsed)
    except Done as done:
        print(done.line)
        return done.code
    except Spent as error:
        if "secondary" in str(error).lower():
            print("GitHub is limiting requests made close together: wait a minute, then run this again.", file=sys.stderr)
        else:
            when = reset_time(github)
            print(f"GitHub's API quota is spent{f' until {when}' if when else ''}. Every session on this account "
                  "shares it: run this again after the reset, not before.", file=sys.stderr)
        return 1
    except RuntimeError as error:
        print(f"{error}\nNothing more was changed; run this again once that is fixed.", file=sys.stderr)
        return 1
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
