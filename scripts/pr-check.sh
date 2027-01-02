#!/bin/bash
# The "PR check" job's logic (.github/workflows/pr-check.yml), runnable locally against any PR or
# commit. docs/pr-check.md explains the check.
#
#   scripts/pr-check.sh route <pr>           # docs, or xcode-cloud for a PR that changes the app
#   scripts/pr-check.sh lint <pr>            # the docs-only path: scripts/lint.sh on its files
#   scripts/pr-check.sh wait <sha> [minutes] # Xcode Cloud's result on a commit; default 40 min
#   scripts/pr-check.sh files <pr>           # the PR's changed paths, renames' old paths too
#   scripts/pr-check.sh classify < paths     # "docs", or "app: <first path that is app code>"
#   scripts/pr-check.sh xcode-cloud          # .github/no-code-paths as Xcode Cloud's rule, JSON
#   scripts/pr-check.sh reverts <base> <head> # fails if head's diff undoes a recent commit on base
#   scripts/pr-check.sh body < body          # fails if a PR body lacks its Card, Verified, Friction
#                                            # PR_AUTHOR=dependabot[bot]: passes, the bot's own body
#   scripts/pr-check.sh push [branch]        # before a push of HEAD to the branch (by default the
#                                            # one checked out): fails if HEAD drops its pushed
#                                            # commits or reverts main; lists the PR's files
#   scripts/pr-check.sh start <branch>       # an empty commit pushed to the branch, from any
#                                            # worktree, when Xcode Cloud never started on it
#
# Needs `gh` signed in (GH_TOKEN in CI). Polls about once a minute. Run it inside a checkout.
# It reads the no-code list from PR_CHECK_BASE (default origin/main), never the working tree,
# so a PR cannot widen the list it is checked against; CI runs main's copy of this script too.
set -euo pipefail

ROOT=$(git rev-parse --show-toplevel)
BASE=${PR_CHECK_BASE:-origin/main}
LIST=".github/no-code-paths"
# They decide the check, so a PR that changes them waits for Xcode Cloud, whatever the list says.
GATE_PATTERN='^(\.github/no-code-paths|scripts/pr-check\.sh|\.github/workflows/.*)$'
# The commit status Xcode Cloud's PR workflow posts; its actions post check runs besides.
XCODE_CLOUD_STATUS="PlusPlus Workout Tracker | PR"
POLL_SECONDS=${PR_CHECK_POLL_SECONDS:-60}
# Below the workflow's timeout-minutes, so the check fails with a message rather than a kill.
MINUTES=40
# Xcode Cloud posts a pending status within a minute of the PR event; none by then means no run.
# Three polls, not ten: whoever watches the PR hears of a run that never started while it is cheap.
START_MINUTES=${PR_CHECK_START_MINUTES:-3}
# How many commits back, along first parents, to look for a run that failed.
EARLIER_COMMITS=5

usage() {
    sed -n '2,20p' "${BASH_SOURCE[0]}" | sed 's/^# \{0,1\}//' >&2
    exit 2
}

repo() {
    echo "${GITHUB_REPOSITORY:-$(gh repo view --json nameWithOwner -q .nameWithOwner)}"
}

# Prints a message as an error annotation in Actions, plainly elsewhere. Always on stderr, which
# the runner reads commands from too, so a caller capturing stdout (route) still shows it.
fail() {
    if [ -n "${GITHUB_ACTIONS:-}" ]; then
        echo "::error title=PR check::$1" >&2
    else
        echo "$1" >&2
    fi
    exit 1
}

require_base() {
    git -C "$ROOT" rev-parse --quiet --verify "$BASE^{commit}" > /dev/null ||
        fail "no commit $BASE here to read $LIST from: fetch it, or set PR_CHECK_BASE"
}

entries() {
    local list
    if list=$(git -C "$ROOT" show "$BASE:$LIST" 2> /dev/null); then
        :
    else
        # Only before the check first merges: main has no list yet.
        echo "no $LIST on $BASE; reading the working tree's" >&2
        list=$(cat "$ROOT/$LIST")
    fi
    grep -v -e '^#' -e '^[[:space:]]*$' <<< "$list"
}

# True when a path matches an entry, with Xcode Cloud's meaning (see the list's header).
is_no_code() {
    local path=$1 entry
    for entry in "${ENTRIES[@]}"; do
        case "$entry" in
            */) [[ "$path" == "$entry"* ]] && return 0 ;;
            */*) [[ "$path" == "$entry" ]] && return 0 ;;
            *) [[ "${path##*/}" == "$entry" ]] && return 0 ;;
        esac
    done
    return 1
}

files() {
    gh api --paginate "repos/$(repo)/pulls/$1/files" \
        --jq '.[] | .filename, (.previous_filename // empty)'
}

classify() {
    local path
    ENTRIES=()
    while IFS= read -r path; do ENTRIES+=("$path"); done < <(entries)
    while IFS= read -r path; do
        [ -n "$path" ] || continue
        if [[ "$path" =~ $GATE_PATTERN ]] || ! is_no_code "$path"; then
            echo "app: $path"
            return
        fi
    done
    echo docs
}

# state, description, and link, separated by \x1f, which unlike a tab keeps an empty field.
xcode_cloud_status() {
    gh api "repos/$(repo)/commits/$1/status" --jq \
        ".statuses[] | select(.context == \"$XCODE_CLOUD_STATUS\")
            | [.state, .description // \"\", .target_url // \"\"] | join(\"\\u001f\")"
}

xcode_cloud_actions() {
    gh api "repos/$(repo)/commits/$1/check-runs" --jq \
        '.check_runs[] | select(.app.slug == "xcode-cloud") | "\(.name): \(.output.title // .conclusion)"'
}

# A sentence naming the newest earlier commit Xcode Cloud ran on, when that run failed: a run
# that never started on a merge from main or an empty commit hides it, since GitHub lists only
# the newest commit's checks. Nothing when no run is found, it passed, or a request fails.
earlier_failure() {
    local sha=$1 line state description url
    for _ in $(seq "$EARLIER_COMMITS"); do
        sha=$(gh api "repos/$(repo)/commits/$sha" --jq '.parents[0].sha // empty') || return 0
        [ -n "$sha" ] || return 0
        line=$(xcode_cloud_status "$sha") || return 0
        [ -n "$line" ] || continue
        IFS=$'\x1f' read -r state description url <<< "$line"
        case "$state" in
            failure | error) echo " Xcode Cloud's last run on this branch, on ${sha:0:8}, failed: \
read it before starting another ($url)." ;;
        esac
        return 0
    done
}

wait_for() {
    local sha=$1 minutes=${2:-$MINUTES} state="" description="" url="" line
    local deadline=$((SECONDS + minutes * 60)) start_deadline=$((SECONDS + START_MINUTES * 60))
    echo "waiting for \"$XCODE_CLOUD_STATUS\" on $sha"
    while :; do
        # A failed request is a poll with no answer, not a failed check.
        line=$(xcode_cloud_status "$sha") || line=""
        if [ -n "$line" ]; then
            IFS=$'\x1f' read -r state description url <<< "$line"
            [ "$state" = pending ] || break
        elif [ -z "$state" ] && [ "$SECONDS" -ge "$start_deadline" ]; then
            fail "Xcode Cloud has not started on $sha after $START_MINUTES min. Either GitHub's \
event never reached it (scripts/pr-check.sh start <branch>, as /pr says), or the PR changed only \
paths Xcode \
Cloud's start condition skips but .github/no-code-paths does not list (docs/pr-check.md).\
$(earlier_failure "$sha")"
        fi
        [ "$SECONDS" -lt "$deadline" ] || fail "Xcode Cloud has not finished on $sha after \
$minutes min: $url"
        sleep "$POLL_SECONDS"
    done

    local actions
    actions=$(xcode_cloud_actions "$sha") || actions=
    [ -n "$actions" ] && echo "$actions"
    case "$state" in
        success) echo "Xcode Cloud passed: $url" ;;
        *)
            if [[ "$description" == [Cc]ancel* ]] && [ -z "$actions" ]; then
                fail "Xcode Cloud cancelled the run before any action started, which usually means \
this month's Xcode Cloud compute hours are spent (App Store Connect, Xcode Cloud, Usage). Once \
they are back, start the run again and re-run this check. $url"
            fi
            fail "Xcode Cloud ${description:-$state}: $url"
            ;;
    esac
}

# Fails when the diff from base and head's merge base to head undoes, in some file, every line one
# of the merge base's last REVERT_WINDOW commits changed there: a line it added is gone, a line it
# removed is back, a binary file is back to the copy before it. A squash onto a newer main with
# `git reset --soft origin/main` does that, recording the branch's stale copies of whatever main
# changed meanwhile (#136 undid #134 so). A file head moves is judged at its new path; one it
# deletes outright counts only when all of the commit that still stands is undone too
# (docs/pr-check.md says why). A revert made with `git revert`, whose message says "This reverts
# commit <sha>" (a short sha too), is meant, and passes. So does a commit whose message says "This
# rewrites commit <sha>": a rename that changes every line a small commit added to a file undoes
# nothing, and the guard cannot tell it from a stale copy.
REVERT_WINDOW=30
reverts() {
    git -C "$ROOT" rev-parse --quiet --verify "$1^{commit}" > /dev/null &&
        git -C "$ROOT" rev-parse --quiet --verify "$2^{commit}" > /dev/null ||
        fail "reverts needs commits $1 and $2 here, with their history: fetch them"
    local found
    found=$(cd "$ROOT" && python3 -I - "$1" "$2" "$REVERT_WINDOW" <<'PY'
import collections, re, subprocess, sys

base, head, window = sys.argv[1:]

def git(*args):
    return subprocess.run(["git", *args], capture_output=True, check=True).stdout

def blob(commit, path):
    found = subprocess.run(["git", "rev-parse", "--quiet", "--verify", f"{commit}:{path}"],
                           capture_output=True)
    return found.stdout.strip() or None

def lines(sha):
    if sha is None:
        return collections.Counter()
    # Without its indentation: a line moved into a deeper or shallower block is still there
    # (#497 moved one of #496's into a helper), and a stale copy still lacks what the commit added.
    return collections.Counter(line.strip() for line in git("cat-file", "blob", sha).splitlines()
                               if line.strip())

def sign(n):
    return (n > 0) - (n < 0)

# None when the commit's change to path no longer stands at the merge base; else whether head,
# at the path or where it moved, undoes it.
def undone(path, parent, commit, merge_base, binary):
    before, after, then = (blob(c, path) for c in (parent, commit, merge_base))
    now = blob(head, moved.get(path, path))
    if binary:
        return now == before if then != before else None
    before, after, now, then = map(lines, (before, after, now, then))
    standing = [line for line in before.keys() | after.keys()
                if after[line] != before[line] and sign(then[line] - before[line]) == sign(after[line] - before[line])]
    if not standing:
        return None
    return all((now[line] - before[line]) * sign(after[line] - before[line]) <= 0 for line in standing)

merge_base = git("merge-base", base, head).decode().strip()
# One diff, renames found as git finds them (half the content alike): the paths head changes, its
# moves as old path to new, and the paths it deletes outright.
changed, moved, deleted = set(), {}, set()
fields = iter(git("diff", "--name-status", "-z", "-M", merge_base, head).decode().split("\0")[:-1])
for status in fields:
    path = next(fields)
    changed.add(path)
    if status.startswith("R"):
        moved[path] = next(fields)
        changed.add(moved[path])
    elif status == "D":
        deleted.add(path)
messages = git("log", "--format=%B", f"{merge_base}..{head}").decode()
meant = re.findall(r"This (?:reverts|rewrites) commit ([0-9a-f]{7,40})", messages)
for commit in git("rev-list", "--first-parent", "-n", window, merge_base).decode().split():
    parents = git("rev-list", "--parents", "-n", "1", commit).decode().split()[1:]
    if not parents or any(commit.startswith(sha) for sha in meant):
        continue
    stat = git("diff", "--numstat", "-z", "--no-renames", parents[0], commit).split(b"\0")
    files = {}
    for entry in stat:
        if entry:
            added, _, path = entry.decode().split("\t", 2)
            files[path] = added == "-"
    judged = {path: undone(path, parents[0], commit, merge_base, files[path])
              for path in files if path in changed}
    paths = [path for path, gone in judged.items() if gone]
    if not paths:
        continue
    # A path head still has, here or moved, is judged alone. One it deletes counts only when the
    # rest of what the commit changed, as far as that still stands, is undone too.
    if all(path in deleted for path in paths):
        rest = (undone(path, parents[0], commit, merge_base, binary)
                for path, binary in files.items() if path not in judged)
        if len(paths) < sum(result is not None for result in [*judged.values(), *rest]):
            continue
    paths = [f"{path} (at {moved[path]})" if path in moved else path for path in paths]
    subject = git("log", "-1", "--format=%h %s", commit).decode().strip()
    listed = ", ".join(paths[:5]) + (f", and {len(paths) - 5} more" if len(paths) > 5 else "")
    print(f"{subject}: undone in {listed}")
PY
    )
    if [ -n "$found" ]; then
        echo "$found" >&2
        fail "this diff undoes what the commits above added to main. A squash onto a newer main \
(git reset --soft origin/main) does that: merge origin/main into the branch instead, and squash, \
if at all, onto git merge-base HEAD origin/main (/pr). A revert that is meant is made with git \
revert, whose \"This reverts commit <sha>\" line passes this check; deleting all a commit \
added is such a revert. A rename that rewrote every line a commit added to a file, losing none \
of it, says so in a commit message: \"This rewrites commit <sha>\"."
    fi
    echo "reverts nothing main added in its last $REVERT_WINDOW commits"
}

# What a push of HEAD to the branch would publish, checked before it: every commit already on
# origin/<branch> is still in HEAD (a rebase, reset, or amend of a pushed branch drops them, a
# verifier's tests among them, and its push needs a force push agents are denied), nothing main
# added recently is undone (reverts), and the files the PR would change are listed last, for
# whoever pushes to check against the change's scope. A detached HEAD, a verifier's, names the
# branch.
#
#   push_check [branch]
push_check() {
    local branch=${1:-}
    [ -n "$branch" ] || branch=$(git -C "$ROOT" symbolic-ref --quiet --short HEAD) ||
        fail "HEAD is detached: name the branch the push goes to, scripts/pr-check.sh push <branch>"
    git -C "$ROOT" fetch --quiet origin main "$branch" 2> /dev/null ||
        git -C "$ROOT" fetch --quiet origin main ||
        echo "could not fetch origin; checking against the copies here" >&2
    if git -C "$ROOT" rev-parse --quiet --verify "refs/remotes/origin/$branch" > /dev/null &&
        ! git -C "$ROOT" merge-base --is-ancestor "origin/$branch" HEAD; then
        fail "HEAD lacks commits that are on origin/$branch. Pushed by someone else (a verifier's \
tests): git merge origin/$branch. Rewritten here by a rebase, reset, or amend: put them back with \
git merge origin/$branch too, and bring main in only by git merge origin/main."
    fi
    reverts origin/main HEAD
    echo "the PR's files; stop on one outside the change's scope:"
    git -C "$ROOT" diff --stat origin/main...HEAD
}

# For a push Xcode Cloud never started on: an empty commit on the branch's tip at origin, made
# and pushed with no checkout of the branch, so it runs from any worktree and nothing is typed
# for zsh to read `$commit:refs` as a modifier in. The branch's own worktree pulls it afterward.
#
#   start <branch>
start() {
    local branch=$1 tip commit
    git -C "$ROOT" fetch --quiet origin "$branch" || fail "could not fetch $branch from origin"
    tip=$(git -C "$ROOT" rev-parse FETCH_HEAD)
    commit=$(git -C "$ROOT" commit-tree "${tip}^{tree}" -p "$tip" -m "Start Xcode Cloud")
    git -C "$ROOT" push --quiet origin "${commit}:refs/heads/${branch}"
    echo "pushed ${commit:0:8}, an empty commit on ${tip:0:8}, to $branch; a worktree on it needs git pull"
}

route() {
    local paths verdict
    require_base
    # Not a pipe: classify stops at the first app path, which would end files with SIGPIPE.
    paths=$(files "$1")
    verdict=$(classify <<< "$paths")
    if [ "$verdict" = docs ]; then
        echo "docs-only: every changed path is in $BASE's $LIST" >&2
        echo docs
    else
        echo "changes the app (${verdict#app: }), so Xcode Cloud's result decides" >&2
        echo xcode-cloud
    fi
}

lint() {
    local paths path existing=()
    paths=$(files "$1")
    while IFS= read -r path; do
        [ -f "$ROOT/$path" ] && existing+=("$path")
    done <<< "$paths"
    if [ "${#existing[@]}" -eq 0 ]; then
        echo "nothing left to lint: the PR only deletes files"
        return
    fi
    cd "$ROOT"
    scripts/lint.sh "${existing[@]}"
}

# The lines the nightly retro reads in every PR body (.github/pull_request_template.md), each as
# "Name:" (or "Name, ...:") or a "## Name" heading, bold or not. A body edited on GitHub arrives with CRLF endings.
# Dependabot writes its own body, with none of them and no session behind it, so its PRs pass.
BODY_EXEMPT="dependabot[bot]"
body() {
    local text name missing=()
    text=$(tr -d '\r')
    if [ "${PR_AUTHOR:-}" = "$BODY_EXEMPT" ]; then
        echo "$BODY_EXEMPT's PR: its body is the bot's own, with no Card, Verified, or Friction to check"
        return
    fi
    for name in Card Verified Friction; do
        grep -Eq "^(#+ *)?(\*\*)?$name(\*\*)?( *[:,]|\**$)" <<< "$text" || missing+=("$name")
    done
    if [ "${#missing[@]}" -gt 0 ]; then
        fail "the PR body lacks a line for each of: ${missing[*]}. The nightly retro reads them: add them as in .github/pull_request_template.md (\"none\" is an answer) with gh pr edit, and the check runs again"
    fi
    # `board.sh settle` moves a card by this word: a merged PR often leaves part of its card to build.
    if grep -E '^\W*Card\b.*itemId=' <<< "$text" | grep -qviE '^\W*Card\W+(finishes|part of) \['; then
        fail "the Card line links a card without saying whether this PR ends it: write \"Card: finishes [title](link)\" when nothing is left to build once it merges, else \"Card: part of [title](link)\", with gh pr edit, and the check runs again"
    fi
    echo "the body has its Card, Verified, and Friction lines"
}

xcode_cloud_rule() {
    entries | python3 -I -c '
import json, sys
matchers = []
for entry in sys.stdin.read().split():
    if entry.endswith("/"):
        matchers.append({"directory": entry.rstrip("/")})
    elif "/" in entry:
        folder, name = entry.rsplit("/", 1)
        matchers.append({"directory": folder, "fileName": name})
    else:
        matchers.append({"fileName": entry})
print(json.dumps({"mode": "DO_NOT_START_IF_ALL_FILES_MATCH", "matchers": matchers}, indent=2))
'
}

case "${1:-}" in
    route) [ "$#" -eq 2 ] || usage; route "$2" ;;
    lint) [ "$#" -eq 2 ] || usage; lint "$2" ;;
    files) [ "$#" -eq 2 ] || usage; files "$2" ;;
    classify) require_base; classify ;;
    wait) [ "$#" -ge 2 ] || usage; wait_for "$2" "${3:-}" ;;
    xcode-cloud) require_base; xcode_cloud_rule ;;
    reverts) [ "$#" -eq 3 ] || usage; reverts "$2" "$3" ;;
    body) [ "$#" -eq 1 ] || usage; body ;;
    push) [ "$#" -le 2 ] || usage; push_check "${2:-}" ;;
    start) [ "$#" -eq 2 ] || usage; start "$2" ;;
    *) usage ;;
esac
