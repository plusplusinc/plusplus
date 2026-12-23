#!/bin/bash
# Moves cards nobody is working on out of In Progress (`board.sh settle`), then removes finished
# work from this clone: linked worktrees and local branches whose work already landed. Runs in the background at the start of every session, and by hand; run from a worktree,
# it runs the main checkout's copy.
#
# Finished means the branch tip is in origin/main, or is the head (or an ancestor of the head) of
# a merged PR, or every one of its commits' patches is in a merged PR's head (the PR was rebased
# on GitHub). Merges are squashed, so a merged branch's own commits never reach main and git
# alone cannot tell it is done; the PR can. An agent's worktree, `agent-<id>`, on a branch and
# untouched for a day is finished too once its own commits' lines are on origin/main (see
# lines_on_main), and named with the reason when they aren't; its branch stays, as no merged PR
# holds it, so nothing committed is lost. A worktree
# left detached at a commit not in main is finished once a merged PR's head, under any branch
# name, contains its commit (a verifier's isolation worktree that Claude Code kept sits detached
# at the PR's commit); one detached at a commit in main, such as a worktree of main added to
# compare with, goes by the day rule below, since every recent main commit is in some merged PR's
# head. Kept: a worktree that is locked (a live agent holds it), which tidy names in a line, a
# worktree with uncommitted changes, a branch with commits no merged PR contains (but for the
# agent's worktree above), and a worktree touched in the last day whose branch has no
# merged PR (an agent's fresh worktree starts at main with nothing committed yet), and a worktree
# that a running process has as its working directory, such as a Claude session started in it or a
# shell in it, which tidy names in a line (on 2026-11-11 a verifier's tidy removed the live lead's
# worktree). A session started elsewhere that works in a worktree by path does not count. Kept
# too, and named in a line: a finished worktree whose gitignored .slices/, a lead's working files,
# names a board card not yet Done, or one the board doesn't have, or when the board can't be read,
# since `git worktree remove` deletes those files with it; files there that name no card go with
# it. A
# worktree left detached keeps the branch it last left (on 2026-11-13 an agent detached its lead's
# worktree and a tidy deleted the lead's fresh branch, which was at main). Closed but
# unmerged PRs are never cleaned up; their work may still be wanted. A removed worktree's own
# simulator, "PlusPlus <worktree>" (see scripts/common.sh), is shut down and deleted with it, and
# so is the recorded simulator of a worktree removed by hand; this is the only script that deletes
# a simulator. A worktree's extras, "PlusPlus <worktree> <label>" from `scripts/sim.sh create`, go
# whenever its own does. A worktree simulator, or an extra, booted but unused for 30 minutes
# (PLUSPLUS_SIM_IDLE_MINUTES) is shut down, and one shut down and unused for a day
# (PLUSPLUS_SIM_DELETE_HOURS) is deleted
# though its worktree stays, unless an xcodebuild runs in that worktree; the worktree's next run
# creates it again. The main checkout's simulator, and one with no record (a person's), are never
# deleted for sitting unused. A file or folder in .slices/ goes too once every board card it names
# (by item id, PVTI_...) is Done, unless it is named after a live worktree or branch; one that names none, or a
# card the board doesn't have, is kept. It keeps the simulator runtimes on the newest iOS,
# Xcode's SDK: it downloads that runtime when missing, then deletes older ones. Last, it deletes
# the build folders in the .build/ of an agent's worktree idle a day (see the end).
#
#   scripts/tidy.sh            # remove, and print each thing removed
#   scripts/tidy.sh --dry-run  # print what would be removed
set -euo pipefail

DRY_RUN=0
case "${1:-}" in
    "") ;;
    --dry-run) DRY_RUN=1 ;;
    *)
        echo "usage: scripts/tidy.sh [--dry-run]" >&2
        exit 64
        ;;
esac

ROOT=$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)
cd "$ROOT"
# Only the main checkout tidies. A linked worktree, whose .git is a file, may be the thing to
# remove, so from one this runs the main checkout's copy: most sessions start in a worktree, and
# a tidy that did nothing from one left finished work until a session started in the main checkout.
if [ ! -d .git ]; then
    main=$(dirname "$(git rev-parse --path-format=absolute --git-common-dir)")
    exec "$main/scripts/tidy.sh" "$@"
fi
source "$ROOT/scripts/common.sh"

FRESH_SECONDS=$((24 * 60 * 60))

run() {
    echo "tidy: $*"
    [ "$DRY_RUN" -eq 1 ] || "$@" > /dev/null
}

# Turns on .claude/hooks/pre-push, the main checkout's copy, for every worktree. A hooks folder
# someone set themselves stays.
git config core.hooksPath > /dev/null || run git config core.hooksPath "$ROOT/.claude/hooks"

# Fetches over HTTPS with gh's token, whatever the clone's remote or git's credential setup: a
# session started from the phone has no SSH key, and gh, which tidy needs below, is signed in.
fetch() {
    GIT_TERMINAL_PROMPT=0 git -c credential.helper= -c 'credential.helper=!gh auth git-credential' \
        -c url.https://github.com/.insteadOf=git@github.com: \
        -c url.https://github.com/.insteadOf=ssh://git@github.com/ fetch --quiet "$@"
}

fetch --prune origin

# Cards whose work ended leave In Progress first, since what goes below depends on which are Done.
settle=("$ROOT/scripts/board.sh" settle)
[ "$DRY_RUN" -eq 0 ] || settle+=(--dry-run)
if settled=$("${settle[@]}" 2>&1); then
    [ -z "$settled" ] || sed 's/^/tidy: card to /' <<< "$settled"
else
    echo "tidy: could not move finished cards: $(tail -1 <<< "$settled")"
fi

# "<branch> <head sha> <number>" for every merged PR.
MERGED=$(gh pr list --state merged --limit 500 --json headRefName,headRefOid,number \
    --jq '.[] | "\(.headRefName) \(.headRefOid) \(.number)"')

# Shuts down and deletes a worktree's own simulator and its extras, those it has, saying why when
# given a reason. Fails when it could not delete one. With --if-shut-down, for a worktree still
# there, it deletes them only while all are shut down and otherwise fails, deleting none: a
# script that boots a simulator is mid-run on it.
#
#   delete_simulator [--if-shut-down] <worktree path or name> [reason]
delete_simulator() {
    local only_shut_down=0 status=0 rows udid state name
    [ "$1" = --if-shut-down ] && only_shut_down=1 && shift
    rows=$(checkout_simulators "$(worktree_simulator "$1")") || return 1
    [ -n "$rows" ] || return 0
    if [ "$only_shut_down" -eq 1 ]; then
        while IFS=$'\t' read -r udid state name; do
            [ "$state" = Shutdown ] && continue
            echo "tidy: kept simulator \"$name\": ${state:-in an unknown state}, so a script is using it"
            status=1
        done <<< "$rows"
        [ "$status" -eq 0 ] || return 1
    fi
    while IFS=$'\t' read -r udid state name; do
        echo "tidy: delete simulator \"$name\"${2:+, $2}"
        [ "$DRY_RUN" -eq 1 ] && continue
        # A failure here says so and lets the rest of the run go on.
        if ! { [ "$state" != Booted ] || xcrun simctl shutdown "$udid"; } || ! xcrun simctl delete "$udid"; then
            echo "tidy: could not delete simulator \"$name\" ($udid); agents are denied simctl delete, so ask the maintainer to delete it" >&2
            status=1
        fi
    done <<< "$rows"
    return "$status"
}

# Whether a merged PR contains this tip. Fetches the PR's head when the commit is not local.
in_merged_pr() {
    local branch="$1" tip="$2" name head number base own
    while read -r name head number; do
        [ "$name" = "$branch" ] || continue
        [ "$tip" = "$head" ] && return 0
        git cat-file -e "$head^{commit}" 2> /dev/null ||
            fetch origin "pull/$number/head" 2> /dev/null || continue
        git merge-base --is-ancestor "$tip" "$head" && return 0
        # `gh pr update-branch --rebase` rewrites a PR's commits, so a worktree's older tip is no
        # ancestor of the merged head; it is still merged when each of its commits has its patch
        # there. A failed git command, or a tip with no commits of its own, never counts.
        base=$(git merge-base "$tip" origin/main) || continue
        own=$(git cherry "$head" "$tip" "$base") || continue
        [ -n "$own" ] && ! grep -q '^+' <<< "$own" && return 0
    done <<< "$MERGED"
    return 1
}

in_main() {
    git merge-base --is-ancestor "$1" origin/main
}

# For each "<path>\t<tip>" line it reads, whether the work the tip's own commits hold is on
# origin/main line by line, though under other commits: a verifier's tests reach main inside the
# builder's PR, so its worktree's commit is in no merged PR. Prints "<path>\t<why not>", with an
# empty why when it is, which needs every file it changes to pass and at least one line it adds
# of 20 characters or more (a lone `}` is on main by chance). A changed file passes when main has
# it with the tip's mode and, for text, has each non-blank line the commits add (one the tip
# holds more often than the base) at least as often as the tip (a line added twice, present once,
# fails), and holds each line they take out no more often than the tip; or, for a binary file,
# the tip's very blob. A file it deletes passes when main lacks it too. A file main lacks, a
# submodule, or one the commits add no non-blank line to fails: a deletion alone leaves no line
# to look for. A rename is a deletion and an addition, each checked. One Python for all of them,
# as its start costs more than its git calls; any error keeps the worktree, with the error.
lines_on_main() {
    python3 -I -c '
import subprocess, sys
from collections import Counter
def git(*args, stdin=None):
    return subprocess.run(["git", "--literal-pathspecs", *args], input=stdin, capture_output=True, check=True).stdout
# Four git calls in all: the base, what changed, those paths on main, and every blob at once.
def why(tip):
    try:
        base = git("merge-base", tip, "origin/main").decode().strip()
        fields = git("diff", "--no-renames", "--raw", "-z", "--no-abbrev", base, tip).split(b"\0")[:-1]
        changes = [(meta.decode().split()[1:], path) for meta, path in zip(fields[0::2], fields[1::2])]
        main = {}
        if changes:
            for entry in git("ls-tree", "-z", "origin/main", "--", *(path for _, path in changes)).split(b"\0")[:-1]:
                info, path = entry.split(b"\t", 1)
                main[path] = info.decode().split()
        wanted = {sha for (_, old, new, _), _ in changes for sha in (old, new)} | {m[2] for m in main.values()}
        out, blobs = git("cat-file", "--batch", stdin="".join(f"{sha}\n" for sha in wanted).encode()), {}
        while out:
            header, out = out.split(b"\n", 1)
            sha, *kind_size = header.decode().split()
            if len(kind_size) == 2:  # else "missing": the null sha, or a commit of a submodule
                size = int(kind_size[1])
                blobs[sha], out = out[:size], out[size + 1:]
    except subprocess.CalledProcessError as error:
        return f"git {error.cmd[2]} failed, so it could not be compared with origin/main"
    evidence = False
    for (mode, old, new, status), path in changes:
        name, on_main = path.decode(errors="replace"), main.get(path)
        if status == "D":
            if on_main:
                return f"its commits delete {name}, which origin/main still has"
            continue
        if not on_main:
            return f"its commits change {name}, which origin/main lacks"
        if "160000" in (mode, on_main[0]):
            return f"its commits change the submodule {name}"
        if on_main[0] != mode:
            return f"its commits give {name} mode {mode}, and origin/main has {on_main[0]}"
        if new == old:  # its mode alone changed, and main has that mode
            continue
        before, after = blobs.get(old, b""), blobs[new]
        if b"\0" in before[:8000] + after[:8000]:  # binary, as git tells
            if on_main[2] != new:
                return f"its commits change the binary file {name}, and origin/main has another"
            continue
        before, after = Counter(before.splitlines()), Counter(after.splitlines())
        on = Counter(blobs[on_main[2]].splitlines())
        added = [line for line in after if line.strip() and after[line] > before[line]]
        if not added:
            return f"its commits add no non-blank line to {name}, so lines on origin/main cannot show it landed"
        missing = [line for line in added if on[line] < after[line]]
        if missing:
            first = missing[0].strip().decode(errors="replace")[:60]
            return f"{len(missing)} line(s) its commits add are not on origin/main, the first in {name}: {first}"
        kept = [line for line in before if line.strip() and before[line] > after[line] and on[line] > after[line]]
        if kept:
            first = kept[0].strip().decode(errors="replace")[:60]
            return f"{len(kept)} line(s) its commits take out are still on origin/main, the first in {name}: {first}"
        evidence = evidence or any(len(line.strip()) >= 20 for line in added)
    if not changes:
        return "its commits add up to no change, so nothing shows their work is on origin/main"
    return "" if evidence else "its commits add no line of 20 characters or more, too few to tell their work is on origin/main"
for line in sys.stdin:
    path, tip = line.rstrip("\n").rsplit("\t", 1)
    try:
        reason = why(tip)
    except Exception as error:  # any surprise keeps the worktree, and says so
        reason = f"comparing it with origin/main failed: {error!r}"[:200]
    print(f"{path}\t{reason}")
'
}

# Whether some merged PR's head contains this tip, whatever its branch: a worktree left detached at
# a PR's commit, such as a verifier's own when Claude Code kept it, names no branch to look the PR
# up by. Only heads already in this clone count; one git call answers for all of them.
LOCAL_HEADS=
in_any_merged_pr() {
    [ -n "$LOCAL_HEADS" ] || LOCAL_HEADS=$(awk '{ print $2 }' <<< "$MERGED" |
        git cat-file --batch-check='%(objectname) %(objecttype)' | awk '$2 == "commit" { print $1 }')
    [ -n "$LOCAL_HEADS" ] && [ -z "$(printf '%s\n--not\n%s\n' "$1" "$LOCAL_HEADS" | git rev-list --stdin -n 1)" ]
}

# stat's flags for a modification time: the Mac's, or Linux's, where "PR check" runs the tests.
MODIFIED=(-f %m)
[ "$(uname)" = Darwin ] || MODIFIED=(-c %Y)

# Seconds since anything in a worktree's git state changed (index, HEAD, a commit). Fails when
# git can't read the worktree.
idle_seconds() {
    local git_dir newest
    git_dir=$(git -C "$1" rev-parse --absolute-git-dir 2> /dev/null) || return 1
    newest=$(stat "${MODIFIED[@]}" "$git_dir/HEAD" "$git_dir/index" "$git_dir/logs/HEAD" 2> /dev/null | sort -n | tail -1)
    [ -n "$newest" ] || return 1
    echo $(($(date +%s) - newest))
}

# "<pid>\t<command>\t<working directory>" for every running process this user can see, read at the
# start, and again before a build folder is deleted.
# lsof fails on a process it cannot read, so its status says nothing; an empty list, which tidy's
# own process alone rules out, means it listed nothing.
read_cwds() {
    CWDS=$(lsof -a -d cwd -Fpcn 2> /dev/null |
        awk '/^p/ { pid = substr($0, 2) } /^c/ { cmd = substr($0, 2) } /^n/ { print pid "\t" cmd "\t" substr($0, 2) }' ||
        true)
}
read_cwds

# Prints why a worktree stays in use: "<command> (pid <pid>) works in it" for a process working in
# it or a folder inside it, or that it could not be checked; nothing when no process uses it. Tidy's
# own callers are not exempt: a subagent runs inside its lead's process, so the process that ran
# tidy may be the live session the worktree belongs to. An agent done with a worktree removes it
# with `git worktree remove` and leaves tidy its simulator.
in_use_by() {
    local path
    if [ -z "$CWDS" ] || ! path=$(cd "$1" && pwd -P); then
        echo "tidy could not check which processes work in it"
        return
    fi
    local pid cmd
    IFS=$'\t' read -r pid cmd < <(WORKTREE="$path" awk -F'\t' '
        $3 == ENVIRON["WORKTREE"] || index($3, ENVIRON["WORKTREE"] "/") == 1 { print $1 "\t" $2; exit }
    ' <<< "$CWDS") || return 0
    # lsof's name for a Claude session is its version (2.1.323); ps names the program, claude.
    echo "$(ps -o comm= -p "$pid" 2> /dev/null || echo "$cmd") (pid $pid) works in it"
}

# The board's card ids, all of them in KNOWN_IDS and the Done ones in DONE_IDS, from one
# `board.sh list` request on first need. Fails when reading it fails, with the error's last line
# in BOARD_ERROR.
BOARD_OK=
read_board() {
    if [ -z "$BOARD_OK" ]; then
        local rows
        if rows=$("$ROOT/scripts/board.sh" list 2>&1); then
            # A row is "<id>  <status>\t<feature>\t<title>".
            KNOWN_IDS=$(awk '{ print $1 }' <<< "$rows" | sort -u)
            DONE_IDS=$(awk -F'\t' '$1 ~ /  Done$/ { split($1, f, " "); print f[1] }' <<< "$rows" | sort -u)
            BOARD_OK=yes
        else
            BOARD_ERROR=$(tail -1 <<< "${rows:-board.sh list failed with no output}")
            BOARD_OK=no
        fi
    fi
    [ "$BOARD_OK" = yes ]
}

# The card ids (PVTI_...) these files name, one a line, sorted.
named_cards() {
    grep -rhoE 'PVTI_[A-Za-z0-9_-]+' "$@" 2> /dev/null | sort -u || true
}

# The first list's ids that the second lacks, comma-joined: with $KNOWN_IDS, the cards the board
# doesn't have; with $DONE_IDS, those not Done. Needs read_board first.
cards_not_in() {
    comm -23 <(echo "$1") <(echo "$2") | paste -sd, -
}

# The branch a detached worktree last left, from its HEAD's reflog: "checkout: moving from <branch>
# to <commit>". A session's worktree left detached, such as one an agent checked a PR's commit out
# in, still belongs to that branch, and a session's fresh branch, at main, would read as finished.
left_branch() {
    local from
    while read -r from; do
        git show-ref --verify --quiet "refs/heads/$from" && echo "$from" && return
    done < <(git -C "$1" reflog --format=%gs 2> /dev/null | sed -n 's/^checkout: moving from \([^ ]*\) to .*/\1/p')
    return 0
}

# "<path>\t<why not>" for each agent's worktree on a branch, untouched for a day, with commits
# main lacks, from lines_on_main. Only an agent's, `agent-<id>` from Claude Code's isolation: one
# a person's session or the Claude app made goes when its PR merges, or its session is archived.
# Only one on a branch, which keeps its commits once the worktree goes; a detached one's would be
# left to git's garbage collection.
candidates=$(git worktree list --porcelain | awk '
    /^worktree / { path = substr($0, 10) } /^branch / { print path }' | while read -r path; do
    if [[ "${path##*/}" == agent-* ]] && tip=$(git -C "$path" rev-parse HEAD 2> /dev/null) &&
        ! in_main "$tip" &&
        [ "$(idle_seconds "$path")" -gt "$FRESH_SECONDS" ]; then
        printf '%s\t%s\n' "$path" "$tip"
    fi
done)
AGENT_LINES=
if [ -n "$candidates" ] && ! AGENT_LINES=$(lines_on_main <<< "$candidates"); then
    echo "tidy: could not compare agents' worktrees with origin/main; kept them all" >&2
    AGENT_LINES=
fi

# A worktree folder deleted by hand stays listed until `git worktree prune`, and every git
# command in it fails. Prune first, so its simulator goes below. Prune leaves a locked one alone,
# so one left detached at a commit no branch or tag holds is locked first, naming the commit,
# which pruning would leave to git's garbage collection.
while IFS=$'\t' read -r gone_path head; do
    [ ! -d "$gone_path" ] || continue
    [ -z "$(git for-each-ref --contains "$head" refs/heads refs/tags refs/remotes 2> /dev/null)" ] ||
        continue
    echo "tidy: kept $gone_path: its folder is gone, and it was detached at $head, which no branch holds"
    [ "$DRY_RUN" -eq 1 ] || git worktree lock --reason "folder gone; detached at $head" "$gone_path"
done < <(git worktree list --porcelain | awk '
    function emit() { if (path != "" && detached && !locked) print path "\t" head; path = "" }
    /^worktree / { emit(); path = substr($0, 10); detached = 0; locked = 0 }
    /^HEAD / { head = substr($0, 6) } /^detached/ { detached = 1 } /^locked/ { locked = 1 }
    END { emit() }')
gone=$(git worktree prune --dry-run --verbose 2>&1)
if [ -n "$gone" ]; then
    echo "tidy: prune worktrees whose folder is gone:" $(sed 's/^Removing worktrees\/\([^:]*\):.*/\1/' <<< "$gone")
    [ "$DRY_RUN" -eq 1 ] || git worktree prune
fi

# Worktrees first: a branch cannot be deleted while one has it checked out. The removed ones are
# kept in a list, so that a dry run, which removes nothing, still lists the branches they free.
removed=()
while IFS=$'\t' read -r lock path branch; do
    [ "$path" = "$ROOT" ] && continue
    if ! status=$(git -C "$path" status --porcelain 2> /dev/null) ||
        ! tip=$(git -C "$path" rev-parse HEAD 2> /dev/null); then
        echo "tidy: kept $path: git can't read it"
        continue
    fi
    [ -z "$status" ] || continue
    prs=$([ -z "$branch" ] || awk -v b="$branch" '$1 == b { print "#" $3 }' <<< "$MERGED" | paste -sd, -)
    # The agent's worktree's entry, "=" and why not, "=" alone when every line is on main.
    entry=$(WORKTREE="$path" awk -F'\t' '$1 == ENVIRON["WORKTREE"] { print "=" $2; exit }' <<< "$AGENT_LINES")
    if { [ -n "$branch" ] && in_merged_pr "$branch" "$tip"; } ||
        { [ -z "$branch" ] && ! in_main "$tip" && in_any_merged_pr "$tip"; } ||
        { in_main "$tip" && [ "$(idle_seconds "$path")" -gt "$FRESH_SECONDS" ]; } ||
        [ "$entry" = "=" ]; then
        # `git worktree remove` refuses a locked worktree, and under set -e its failure would end
        # the run before the simulators below are tidied.
        if [ "$lock" = locked ]; then
            echo "tidy: kept $path: finished, but locked, so an agent holds it"
            continue
        fi
        use=$(in_use_by "$path")
        if [ -n "$use" ]; then
            echo "tidy: kept $path: finished, but $use"
            continue
        fi
        named=$(named_cards "$path/.slices")
        if [ -n "$named" ]; then
            if ! read_board; then
                echo "tidy: kept $path: finished, but reading the board for its .slices/ failed: $BOARD_ERROR"
                continue
            fi
            unknown=$(cards_not_in "$named" "$KNOWN_IDS")
            if [ -n "$unknown" ]; then
                echo "tidy: kept $path: finished, but its .slices/ names $unknown, which the board doesn't have"
                continue
            fi
            open=$(cards_not_in "$named" "$DONE_IDS")
            if [ -n "$open" ]; then
                echo "tidy: kept $path: finished, but its .slices/ holds files for $open, not Done yet"
                continue
            fi
        fi
        if ! run git worktree remove "$path"; then
            echo "tidy: kept $path: git worktree remove failed" >&2
            continue
        fi
        delete_simulator "$path" || true
        removed+=("$path")
    elif [ -n "$prs" ]; then
        # A conflict resolved while GitHub rebased the PR changes a patch, so nothing here can
        # prove the work landed. Say so rather than keep it silently.
        echo "tidy: kept $path: $prs merged, but its head lacks a patch from here;" \
            "compare them, then remove it by hand"
    elif [ -n "$entry" ]; then
        echo "tidy: kept $path: ${entry#=}"
    fi
done < <(git worktree list --porcelain | awk '
    function emit() { if (path != "") print lock "\t" path "\t" branch; path = "" }
    /^worktree / { emit(); path = substr($0, 10); branch = ""; lock = "open" }
    /^branch / { branch = substr($0, 19) }
    /^locked/ { lock = "locked" }
    END { emit() }')

# A worktree removed with `git worktree remove`, such as one of main added to compare with, leaves
# its simulator. scripts/common.sh records each worktree simulator it uses; delete the recorded
# ones whose worktree is gone, and drop their records.
RECORDS="$ROOT/.git/plusplus-simulators"
if [ -d "$RECORDS" ]; then
    live=$(git worktree list --porcelain | awk '/^worktree /{print substr($0,10)}' |
        while read -r path; do basename "$path"; done)
    for record in "$RECORDS"/*; do
        [ -e "$record" ] || continue
        name=$(basename "$record")
        grep -qxF "$name" <<< "$live" && continue
        if delete_simulator "$name" && [ "$DRY_RUN" -eq 0 ]; then
            rm "$record"
        fi
    done
fi

# A worktree simulator unused for a day, though its worktree stays: delete it and drop its record,
# and ensure_simulator creates both again on the worktree's next run. This comes before the idle
# shutdown below, which only shuts one down, so one booted at the start of the run waits for the
# next. In a dry run a worktree listed above as removed still shows here; it is skipped. A script
# may have used the simulator since the list was read, so its record's age is checked again, and
# one that is not shut down when it would be deleted is kept, never shut down: a script that
# touched the record and booted it after that check is mid-run on it, and a later tidy takes it.
if stale=$(stale_worktree_simulators); then
    records=$(simulator_records)
    while IFS=$'\t' read -r name idle; do
        [ -n "$name" ] || continue
        printf '%s\n' "${removed[@]+"${removed[@]##*/}"}" | grep -qxF "$name" && continue
        [ -n "$(find "$records/$name" ! -newermt "-$DELETE_IDLE_SECONDS seconds" 2> /dev/null)" ] || continue
        if delete_simulator --if-shut-down "$name" "unused for $((idle / 3600))h" && [ "$DRY_RUN" -eq 0 ]; then
            rm -f "$records/$name"
        fi
    done <<< "$stale"
else
    echo "tidy: could not list unused simulators; none deleted" >&2
fi

# A worktree simulator left booted and idle by an agent that ended without shutting it down.
while IFS=$'\t' read -r name udid; do
    echo "tidy: shut down simulator \"$name\", idle over $((IDLE_SHUTDOWN_SECONDS / 60))m"
    [ "$DRY_RUN" -eq 1 ] || xcrun simctl shutdown "$udid" || true
done < <(idle_worktree_simulators)

# Each remaining worktree's branch, or for a detached one the branch it left.
checked_out=$(git worktree list --porcelain |
    awk '/^worktree /{path=substr($0,10)} /^branch /{print path "\t" substr($0,19)} /^detached/{print path "\t"}' |
    while IFS=$'\t' read -r path branch; do
        printf '%s\n' "${removed[@]+"${removed[@]}"}" | grep -qxF "$path" && continue
        if [ -n "$branch" ]; then echo "$branch"; else left_branch "$path"; fi
    done)
while read -r branch; do
    [ "$branch" = main ] && continue
    grep -qxF "$branch" <<< "$checked_out" && continue
    tip=$(git rev-parse "refs/heads/$branch")
    if in_main "$tip" || in_merged_pr "$branch" "$tip"; then
        run git branch -D "$branch"
    fi
done < <(git for-each-ref --format='%(refname:short)' refs/heads)

# .slices/ entries of finished cards. One named after a live worktree or local branch (`<name>`,
# `<name>-plan.md`, `<name>.json`), or touched in the last day, is work still going and stays,
# whatever cards it cites. Any other goes once every card it names is Done, read in one `board.sh list` request, made only when
# such an entry names a card. One naming a card the board doesn't have stays, and says so.
SLICES="$ROOT/.slices"
if [ -d "$SLICES" ]; then
    live=$({
        git worktree list --porcelain | awk '/^worktree /{print substr($0,10)}' |
            while read -r path; do basename "$path"; done
        git for-each-ref --format='%(refname:short)' refs/heads
    } | sort -u)
    candidates=()
    for entry in "$SLICES"/* "$SLICES"/.[!.]*; do
        [ -e "$entry" ] || continue
        name=$(basename "$entry")
        owned=false
        while read -r prefix; do
            case "$name" in "$prefix" | "$prefix"-* | "$prefix".*) owned=true && break ;; esac
        done <<< "$live"
        [ -n "$(find "$entry" -newermt "-$FRESH_SECONDS seconds" -print -quit)" ] && owned=true
        $owned || candidates+=("$entry")
    done
    if [ "${#candidates[@]}" -gt 0 ] && grep -rqE 'PVTI_' "${candidates[@]}" 2> /dev/null; then
        if read_board; then
            for entry in "${candidates[@]}"; do
                named=$(named_cards "$entry")
                [ -n "$named" ] || continue
                unknown=$(cards_not_in "$named" "$KNOWN_IDS")
                if [ -n "$unknown" ]; then
                    echo "tidy: kept $entry: it names $unknown, which the board doesn't have"
                elif [ -z "$(cards_not_in "$named" "$DONE_IDS")" ]; then
                    run rm -r "$entry"
                fi
            done
        else
            # A spent quota, or any other board error, leaves everything in place.
            echo "tidy: kept .slices/: reading the board failed: $BOARD_ERROR"
        fi
    fi
fi

# Simulator runtimes: the newest iOS is the one Xcode's SDK targets. When no runtime of it runs
# the iPhone 17 the scripts use (a runtime can carry only a new device), download Xcode's (several
# GB); once one does, delete every older iOS runtime and the simulators left without one, so old
# runtimes never fill the disk. To test an older iOS on purpose, download it by hand; the next
# session's tidy deletes it again.
sdk=$(xcrun --sdk iphonesimulator --show-sdk-version)
# "ready" or "missing", then "<image id> <version>" for each older iOS runtime.
plan=$(python3 -I -c '
import json, subprocess, sys
def simctl(*args):
    return json.loads(subprocess.run(["xcrun", "simctl", *args], capture_output=True, check=True).stdout)
version = lambda v: [int(p) for p in v.split(".")][:2]
sdk = version(sys.argv[1])
iphone = "com.apple.CoreSimulator.SimDeviceType.iPhone-17"
runs = any(r["platform"] == "iOS" and r["isAvailable"] and version(r["version"]) == sdk
           and any(t["identifier"] == iphone for t in r["supportedDeviceTypes"])
           for r in simctl("list", "--json", "runtimes")["runtimes"])
print("ready" if runs else "missing")
for image in simctl("runtime", "list", "-j").values():
    if image["platformIdentifier"] == "com.apple.platform.iphonesimulator" and version(image["version"]) < sdk:
        print(image["identifier"], image["version"])
' "$sdk")
read -r current <<< "$plan"
if [ "$current" = missing ]; then
    echo "tidy: download the iOS $sdk simulator runtime, logging to .build/runtime-download.log"
    # The session hook stops tidy after two minutes, so the download runs in a session of its
    # own, which outlives it. lockf skips it while another is running; its lock dies with it.
    [ "$DRY_RUN" -eq 1 ] || python3 -I -c '
import subprocess, sys
log = open(sys.argv[1], "a")
subprocess.Popen(sys.argv[2:], start_new_session=True, stdin=subprocess.DEVNULL, stdout=log, stderr=log)
' "$ROOT/.build/runtime-download.log" lockf -t 0 "$ROOT/.build/runtime-download.lock" \
        xcodebuild -downloadPlatform iOS
else
    while read -r id version; do
        [ -n "$id" ] || continue
        echo "tidy: delete the iOS $version simulator runtime"
        [ "$DRY_RUN" -eq 1 ] || xcrun simctl runtime delete "$id" || true
    done < <(tail -n +2 <<< "$plan")
    run xcrun simctl delete unavailable
fi

# An agent's worktree kept above, unlocked and idle a day, keeps its build output for good: the
# 32 of them on 2026-12-22 held 57 GB in .build/. Its build folders go, and the worktree, its
# commits, and the rest of .build/ (screenshots, recordings, evidence) stay. A build folder is
# one Xcode's derived data or SwiftPM's build makes, by its contents, whatever an agent named it.
# Only an agent's, `agent-<id>`, never a session's or the main checkout's, and kept while a
# process works in it or names it in its command line, or while anything in .build/ changed in
# the last day (a build writes there without touching git). Each is renamed before it is deleted,
# since the session hook stops tidy after two minutes; a renamed one left over goes next time.
# Last, for the same reason.
while IFS=$'\t' read -r lock path; do
    [[ "${path##*/}" == agent-* ]] && [ -d "$path/.build" ] && [ "$lock" = open ] || continue
    printf '%s\n' "${removed[@]+"${removed[@]}"}" | grep -qxF "$path" && continue
    idle=$(idle_seconds "$path") && [ "$idle" -gt "$FRESH_SECONDS" ] || continue
    [ -z "$(find "$path/.build" -maxdepth 3 -name '.freeing-*' -prune -o \
        -newermt "-$FRESH_SECONDS seconds" -print -quit)" ] || continue
    folders=()
    for folder in "$path"/.build/*/ "$path"/.build/.freeing-*/; do
        folder=${folder%/}
        [ -d "$folder" ] || continue
        if [[ "${folder##*/}" == .freeing-* ]] || { [ -d "$folder/Build" ] && [ -d "$folder/Logs" ]; } ||
            [ -f "$folder/workspace-state.json" ]; then
            folders+=("$folder")
        fi
    done
    [ "${#folders[@]}" -gt 0 ] || continue
    # Read now, not at the start: a lead may resume an agent while tidy frees another.
    read_cwds
    use=$(in_use_by "$path")
    # Into a variable first: grep -q stops reading early, and under pipefail ps's broken pipe
    # would read as no match.
    commands=$(ps -axww -o command=)
    [ -n "$use" ] || ! grep -qF "$path/" <<< "$commands" || use="a running command names it"
    [ ! -e "$(git -C "$path" rev-parse --absolute-git-dir)/locked" ] || use="it is locked"
    if [ -n "$use" ]; then
        echo "tidy: kept $path/.build: $use"
        continue
    fi
    for folder in "${folders[@]}"; do
        echo "tidy: delete $folder, idle $((idle / 86400))d"
        [ "$DRY_RUN" -eq 0 ] || continue
        freeing=$folder
        [[ "${folder##*/}" == .freeing-* ]] || freeing="$path/.build/.freeing-${folder##*/}"
        { [ "$freeing" = "$folder" ] || mv "$folder" "$freeing"; } && rm -rf "$freeing" ||
            echo "tidy: could not delete $folder" >&2
    done
done < <(git worktree list --porcelain | awk '
    function emit() { if (path != "") print lock "\t" path; path = "" }
    /^worktree / { emit(); path = substr($0, 10); lock = "open" }
    /^locked/ { lock = "locked" }
    END { emit() }')
