#!/usr/bin/env python3
"""Lands PRs on main one at a time, whichever sessions are merging, so each runs Xcode Cloud once.

    scripts/merge-line.py land [<pr>] [--head <sha>] [--minutes <n>]   # this branch's PR, or <pr>
    scripts/merge-line.py show                                         # who holds the turn, who waits

main takes a PR only when it is up to date and green, so a PR updated while another is landing
runs for nothing once that one merges. The PRs armed to merge (auto-merge on) are the line, read
from GitHub each time, so sessions share no file. The turn is the armed PR's whose auto-merge was
turned on first (GitHub's `enabledAt`; the lower number on a tie). A PR waits unarmed while another
is armed, so it can't merge past the one holding the turn. With nobody armed it arms, reads the
line again, and keeps the turn only if it was first: two sessions starting at once both arm,
both read the same two times, and the later one turns its auto-merge off and waits. Holding the
turn, it updates its branch from main when behind and waits for GitHub to merge it. A docs-only
PR, which starts no Xcode Cloud run, waits its turn too: merged past the one running, it sends
that one back for another run.

`land` refuses a draft, a PR whose branch a worktree has checked out with commits not yet pushed
or uncommitted changes (naming the worktree), and, with --head, a PR whose head is anything but
<sha> plus updates from main. It leaves the line, turning auto-merge off and saying why, when the
PR's newest "PR check" fails, the PR is closed, or it conflicts with main. It waits --minutes
(default 9, inside a ten-minute Bash call) and then exits 3; running it again picks up from
GitHub's state. Its last line starts with what happened: merged, waits, holds, left, or refused.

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
FIELDS = "number,headRefName,isDraft,mergeStateStatus,autoMergeRequest,statusCheckRollup"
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
        return json.loads(self.run("pr", "list", "--state", "open", "--limit", "100", "--json", FIELDS))


def git(*args, cwd=None, check=True):
    result = subprocess.run(["git", *args], cwd=cwd, capture_output=True, text=True)
    if check and result.returncode:
        raise RuntimeError(f"git {' '.join(args)}: {result.stderr.strip()}")
    return result.stdout.strip() if result.returncode == 0 else None


def holder(prs):
    """The armed PR whose auto-merge went on first, else None."""
    armed = [p for p in prs if p.get("autoMergeRequest")]
    return min(armed, key=lambda p: (p["autoMergeRequest"]["enabledAt"], p["number"]), default=None)


def pr_check(pr):
    """The newest "PR check" on the PR's head, else None: a push cancels the run it replaces,
    and that cancelled run stays listed beside the new one."""
    checks = [c for c in pr.get("statusCheckRollup") or [] if c.get("name") == "PR check"]
    return max(checks, key=lambda c: c.get("startedAt") or "", default=None)


def since(stamp):
    minutes = int((datetime.now(timezone.utc) - datetime.fromisoformat(stamp.replace("Z", "+00:00"))).total_seconds() // 60)
    return f"{minutes} min ago" if minutes < 120 else f"{minutes // 60} h ago"


def worktrees():
    """(path, branch) of every worktree of this repository."""
    found, path = [], None
    for line in git("worktree", "list", "--porcelain").splitlines():
        if line.startswith("worktree "):
            path = line.split(" ", 1)[1]
        elif line.startswith("branch refs/heads/"):
            found.append((path, line.split("refs/heads/", 1)[1]))
    return found


def pushed_head(n):
    """The PR's head as git fetches it, so a worktree's commits can be compared with it."""
    git("fetch", "--quiet", "origin", f"pull/{n}/head")
    return git("rev-parse", "FETCH_HEAD")


def check_worktrees(pr, head):
    """Refuses when a worktree on the PR's branch holds work the PR doesn't."""
    for path, branch in worktrees():
        if branch != pr["headRefName"]:
            continue
        ahead = git("rev-list", "--count", f"{head}..HEAD", cwd=path)
        dirty = git("status", "--porcelain", "--untracked-files=no", cwd=path)
        held = ([f"{ahead} commit{'s' * (ahead != '1')} not yet pushed"] if ahead != "0" else []) + (
            ["uncommitted changes"] if dirty else [])
        if held:
            raise Done(f"refused: #{pr['number']}'s branch is checked out in {path} with {' and '.join(held)}: "
                       "land it once that work is pushed or set aside.", 2)


def check_head(pr, head, given):
    """Refuses unless the PR's head is `given`, or `given` with only merges of main after it."""
    git("fetch", "--quiet", "origin", "main")
    commit = head
    for _ in range(100):
        if commit == given or commit.startswith(given):
            return
        parents = git("rev-list", "--parents", "-n", "1", commit).split()[1:]
        if len(parents) != 2 or git("merge-base", "--is-ancestor", parents[1], "origin/main", check=False) is None:
            break
        commit = parents[0]
    raise Done(f"refused: #{pr['number']}'s head is {head[:9]}, which adds more than updates from main "
               f"to {given[:9]}: check the PR again and land its new head.", 2)


def finished(github, n):
    """The line for a PR no longer open."""
    pr = json.loads(github.run("pr", "view", str(n), "--json", "state,mergeCommit"))
    if pr["state"] == "MERGED":
        raise Done(f"merged #{n} as {pr['mergeCommit']['oid']} ({github.requests} GitHub requests)", 0)
    raise Done(f"left: #{n} was closed.", 2)


def leave(github, pr, why):
    """Turns the PR's auto-merge off, so the next PR's turn comes, and says why."""
    if pr.get("autoMergeRequest"):
        github.run("pr", "merge", str(pr["number"]), "--disable-auto")
    raise Done(f"left: #{pr['number']} left the line, auto-merge off: {why}", 2)


def turn(github, mine):
    """One step of the PR holding the turn: leaves the line, updates it from main, or waits.
    Returns what it waits for."""
    n = mine["number"]
    if mine["isDraft"]:
        leave(github, mine, "it is a draft. Mark it ready and run this again.")
    check = pr_check(mine)
    if check and check.get("conclusion") in FAILED:
        leave(github, mine, f"its PR check ended {check['conclusion'].lower()} ({check.get('detailsUrl')}). "
                            "Fix it, push, and run this again.")
    if mine["mergeStateStatus"] == "DIRTY":
        leave(github, mine, "it conflicts with main. Merge origin/main into the branch, push, and run this again.")
    if mine["mergeStateStatus"] == "BEHIND":
        try:
            github.run("pr", "update-branch", str(n))
        except RuntimeError as error:
            leave(github, mine, f"updating it from main failed ({error}). Merge origin/main into the branch, "
                                "push, and run this again.")
        print(f"#{n} holds the turn: updated from main")
        return "its PR check on the update"
    return "its PR check" if not check or check.get("status") != "COMPLETED" else "GitHub to merge it"


def land(github, number, given, minutes):
    deadline = time.monotonic() + minutes * 60
    prs = github.open_prs()
    if number is None:
        branch = git("branch", "--show-current")
        mine = next((p for p in prs if p["headRefName"] == branch), None)
        if not mine:
            found = json.loads(github.run("pr", "list", "--head", branch, "--state", "all", "--json", "number"))
            if not found:
                raise Done(f"refused: no PR from {branch or 'a detached HEAD'}: open one with /pr first.", 2)
            finished(github, found[0]["number"])
        number = mine["number"]
    mine = next((p for p in prs if p["number"] == number), None)
    if not mine:
        finished(github, number)
    if mine["isDraft"]:
        raise Done(f"refused: #{number} is a draft. Mark it ready, then land it.", 2)
    head = pushed_head(number)
    check_worktrees(mine, head)
    if given:
        check_head(mine, head, given)
    while True:
        first = holder(prs)
        if first is None:
            # Nobody's turn: take it, then read the line again in case another session took it too.
            github.run("pr", "merge", str(number), "--auto", "--squash", "--match-head-commit", head)
            print(f"#{number} armed")
        else:
            if first["number"] == number:
                waiting = f"holds: #{number} holds the turn, waiting for {turn(github, mine)}"
            else:
                if mine.get("autoMergeRequest"):
                    # Armed after the PR holding the turn, so it gives the turn back.
                    github.run("pr", "merge", str(number), "--disable-auto")
                    print(f"#{number} waits: #{first['number']} was armed first")
                waiting = (f"waits: #{number} waits behind #{first['number']}, armed "
                           f"{since(first['autoMergeRequest']['enabledAt'])}. If that PR's session is gone, "
                           f"`gh pr merge {first['number']} --disable-auto` frees the line")
            if time.monotonic() >= deadline:
                raise Done(f"{waiting}: run this again ({github.requests} GitHub requests).", 3)
            time.sleep(POLL)
        prs = github.open_prs()
        mine = next((p for p in prs if p["number"] == number), None)
        if not mine:
            finished(github, number)


def show(github):
    prs = github.open_prs()
    armed = sorted((p for p in prs if p.get("autoMergeRequest")),
                   key=lambda p: (p["autoMergeRequest"]["enabledAt"], p["number"]))
    if not armed:
        print("No PR is armed: the next `land` takes the turn.")
    for place, pr in enumerate(armed):
        check = pr_check(pr) or {}
        state = (check.get("conclusion") or check.get("status") or "not started").lower()
        role = "holds the turn" if place == 0 else "waits"
        print(f"#{pr['number']} {role}, armed {since(pr['autoMergeRequest']['enabledAt'])}: "
              f"{pr['mergeStateStatus'].lower()}, PR check {state} ({pr['headRefName']})")


def reset_time(github):
    """When the GraphQL quota resets, in local time; asking costs nothing."""
    try:
        reply = json.loads(github.run("api", "graphql", "-f", "query={rateLimit{resetAt}}"))
        stamp = reply["data"]["rateLimit"]["resetAt"]
        return datetime.fromisoformat(stamp.replace("Z", "+00:00")).astimezone().strftime("%H:%M %Z")
    except (RuntimeError, Spent, KeyError, ValueError):
        return None


def main(argv):
    if not argv or argv[0] not in ("land", "show"):
        print(USAGE, file=sys.stderr)
        return 64
    github = GitHub()
    try:
        if argv[0] == "show":
            show(github)
            return 0
        args, number, given, minutes = argv[1:], None, None, 9.0
        while args:
            word = args.pop(0)
            if word in ("--head", "--minutes") and args:
                value = args.pop(0)
                if word == "--head":
                    given = value
                else:
                    minutes = float(value)
            elif word.isdigit() and number is None:
                number = int(word)
            else:
                print(f"merge-line.py: unexpected {word!r}\n{USAGE}", file=sys.stderr)
                return 64
        land(github, number, given, minutes)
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
