#!/bin/bash
# Drives the simulator, and the app scripts/run.sh installed on it, without rebuilding.
#
#   scripts/sim.sh screenshot [name]        # .build/screenshots/<name>.png; prints the path
#   scripts/sim.sh shots [name]             # <name>.light.png, .dark.png, .xxxl.png; ends light, large
#   scripts/sim.sh appearance light|dark
#   scripts/sim.sh content-size <category>  # large (the default), extra-extra-extra-large,
#                                           # accessibility-extra-extra-extra-large, ...
#   scripts/sim.sh reset                    # light, large, keyboard not minimized
#   scripts/sim.sh relaunch                 # terminate and launch the installed build
#   scripts/sim.sh log [minutes]            # the app's own log lines, plus errors and faults
#   scripts/sim.sh udid                     # the held simulator's id, for axe and simctl; fails
#                                           # once another checkout has it, so ask in each command
#   scripts/sim.sh erase                    # erase the shared simulator held and reset it;
#                                           # about 25 s, and scripts/run.sh reinstalls the app
#   scripts/sim.sh motion <recording.mov>   # each move in a recording, frame by frame, and its
#                                           # pauses; reads the file, touches no simulator
#   scripts/sim.sh shutdown                 # shut down and give back every simulator this checkout
#                                           # holds; run it when your task reports, passed or failed
#   scripts/sim.sh list                     # who holds each shared simulator, and its last use
#   scripts/sim.sh borrow <device type>     # the shared simulator of another device, such as a
#                                           # narrow phone; prints its name, for PLUSPLUS_SIMULATOR
#   scripts/sim.sh compare [run.sh args]    # scripts/run.sh on origin/main, then on this checkout's
#                                           # commit; prints <name>.main.png's path, then <name>.png's
#   scripts/sim.sh subagent-stop            # for a SubagentStop hook: a builder's, verifier's, or
#                                           # repro's checkout gets `shutdown`; reads the hook's JSON
#
# Appearance, content size, and the keyboard are simulator settings, so they survive relaunches
# and reboots: whatever the last session left behind is what the next screenshot or UI test
# sees. `reset` puts the device back to the defaults, and `shots` always ends with appearance and
# content size back.
source "$(dirname "${BASH_SOURCE[0]}")/common.sh"

SHOTS="$ROOT/.build/screenshots"
SUBSYSTEM="com.plusplusinc.plusplus"
# `erase` erases only a shared simulator this checkout holds. Raw `simctl erase` and `simctl delete`
# are denied to agents, since they take any device, or `all`, and a wrong argument would wipe a
# person's simulators; this script is the permission boundary. Raw `simctl create` is denied too,
# since nothing deletes what an agent makes with it: `borrow` lends the one of each device type.

# UIKit crossfades an appearance change and re-lays out for a content size change after
# `simctl ui` has already returned, and nothing outside the process signals when that is done.
# A capture taken immediately after the change shows the old state; one second later it is
# reliably the new one.
settle() {
    sleep 1
}

ui() {
    xcrun simctl ui "$SIMULATOR_UDID" "$@"
}

# Runs a command inside the simulator. Each invocation prints one spurious "getpwuid_r did not
# find a match" line on stderr; drop only that, so a real failure (the device is shut down, say)
# still explains itself.
device() {
    xcrun simctl spawn "$SIMULATOR_UDID" "$@" 2> >(grep -v getpwuid_r >&2)
}

# A shared iPhone boots with keyboard minimization off (see common.sh). A hardware key event since
# (`axe type`, the rename UI test's key presses) or a boot outside the scripts turns it on. `reset`
# turns it off through the simulator's own `defaults`, not in its file: the next app launched has
# the whole keyboard, and later key events in that boot left it so (iOS 27.3, 2026-12-25). It
# reboots only when the setting still reads on.
reset_keyboard() {
    boot_simulator
    keyboard_minimization_is_off && return
    device defaults write "$KEYBOARD_PREFERENCES" "$KEYBOARD_MINIMIZATION" -bool NO || true
    if ! keyboard_minimization_is_off; then
        echo "keyboard minimization stays on; rebooting $SIMULATOR_NAME with it off" >&2
        reboot_simulator
    fi
}

screenshot() {
    mkdir -p "$SHOTS"
    local path="$SHOTS/$1.png"
    # simctl narrates the capture on stderr; keep it for the failure case only.
    local output
    if ! output=$(xcrun simctl io "$SIMULATOR_UDID" screenshot --type=png -- "$path" 2>&1); then
        echo "$output" >&2
        return 1
    fi
    echo "$path"
}

# Each frame's change from the last different one (mpdecimate drops a recording's repeated
# frames, which simctl writes out of order), as the mean brightness of their difference, 0 to
# 255. A move runs from a frame changing by 0.5 or more to the last such frame before half a
# second with none; a pause is 0.04 s or more inside it (two frames at 60 fps) with no frame
# changing by 0.05, the level a pulsing dot stays under. Tuned on two recordings of one move
# between rows (2026-10-28): the first reads 0.95 s with a 0.133 s pause at 0.158 s, the stall
# that looking at its frames missed and tracking each row's position found; its rework, 0.75 s
# and none.
motion() {
    ffmpeg -hide_banner -nostats -i "$1" -vf \
        "mpdecimate,tblend=all_mode=difference,signalstats,metadata=print:key=lavfi.signalstats.YAVG" \
        -f null - 2>&1 |
        awk '/pts_time:/ { sub(/.*pts_time:/, ""); t = $1 } /YAVG=/ { sub(/.*YAVG=/, ""); print t, $1 }' |
        sort -n |
        awk -v moving=0.5 -v still=0.05 '
            { t[NR] = $1; c[NR] = $2 }
            END {
                i = 1
                while (i <= NR) {
                    while (i <= NR && c[i] < moving) i++
                    if (i > NR) break
                    s = i; e = i
                    for (j = i + 1; j <= NR && t[j] - t[e] < 0.5; j++) if (c[j] >= moving) e = j
                    printf "move at %.3f s, %.2f s long (time from its start, change, bar)\n", t[s], t[e] - t[s]
                    last = s; pauses = ""
                    for (k = s; k <= e; k++) {
                        bar = ""
                        for (b = 0.125; b <= c[k] && b < 40; b += 0.25) bar = bar "#"
                        printf "  %6.3f %5.2f %s\n", t[k] - t[s], c[k], bar
                        if (c[k] < still) continue
                        if (t[k] - t[last] > 0.04)
                            pauses = pauses sprintf("  pause of %.3f s at %.3f s\n", t[k] - t[last], t[last] - t[s])
                        last = k
                    }
                    printf "%s", pauses
                    i = e + 1
                }
                if (NR == 0) print "no frames read" > "/dev/stderr"
            }'
}

# Captures main beside this checkout's commit on the same simulator: checks origin/main out here,
# detached, runs main's scripts/run.sh, keeps its screenshot as <name>.main.png, then checks the
# branch (or the detached commit) out again, on failure too, and runs run.sh there. No second
# worktree or simulator, so nothing is left to remove, and a detached HEAD's unpushed commits
# stay reachable. Uncommitted changes, untracked files included (App/ builds every file in it),
# would ride along to main, so it refuses them. A kill skips the way back, so it prints it first.
#
#   compare [run.sh args]
compare() {
    cd "$ROOT"
    if [ -n "$(git status --porcelain)" ]; then
        echo "compare checks main out here and back: commit the changes first" >&2
        exit 1
    fi
    git fetch --quiet origin main || echo "could not fetch origin main; comparing with the copy here" >&2
    local shot main_shot
    COMPARE_BACK=$(git symbolic-ref --quiet --short HEAD) || COMPARE_BACK=$(git rev-parse HEAD)
    echo "checking out origin/main here; if this stops early, return with: git checkout $COMPARE_BACK" >&2
    trap 'git checkout --quiet "$COMPARE_BACK" || echo "could not return; run: git checkout $COMPARE_BACK" >&2' EXIT
    git checkout --quiet --detach origin/main
    shot=$(scripts/run.sh "$@" | tee /dev/stderr | tail -n 1)
    main_shot="${shot%.png}.main.png"
    mv "$shot" "$main_shot"
    trap - EXIT
    git checkout --quiet "$COMPARE_BACK" || {
        echo "could not return; run: git checkout $COMPARE_BACK" >&2
        exit 1
    }
    shot=$(scripts/run.sh "$@" | tee /dev/stderr | tail -n 1)
    printf '%s\n%s\n' "$main_shot" "$shot"
}

# The command for a SubagentStop hook, once .claude/settings.json has one: when a builder,
# verifier, or repro stops, passed or failed, shuts down the simulator of the checkout in the
# hook's cwd, through that checkout's own `shutdown`, which reaches nothing else. Any other agent's stop
# leaves the simulator alone, since a builder may still be using it. Never fails the hook.
subagent_stop() {
    local dir root
    dir=$(python3 -I -c '
import json, sys
try:
    event = json.load(sys.stdin)
except ValueError:
    event = None
if isinstance(event, dict) and event.get("agent_type") in ("builder", "verifier", "repro"):
    print(event.get("cwd", ""))
') || return 0
    [ -n "$dir" ] && root=$(git -C "$dir" rev-parse --show-toplevel 2> /dev/null) || return 0
    [ -x "$root/scripts/sim.sh" ] || return 0
    "$root/scripts/sim.sh" shutdown || true
}

# These work on the simulator as this checkout left it, so they need the one it holds.
case "${1:-}" in
    screenshot | shots | appearance | content-size | relaunch | log | udid) held_simulator ;;
esac

case "${1:-}" in
    shutdown)
        shared_simulators release
        ;;
    compare)
        shift
        compare "$@"
        ;;
    subagent-stop)
        subagent_stop
        ;;
    borrow)
        if [ $# -ne 2 ]; then
            echo 'usage: scripts/sim.sh borrow <device type>; `xcrun simctl list devicetypes` names the types' >&2
            exit 64
        fi
        SIMULATOR_NAME=
        boot_simulator "$2"
        echo "$SIMULATOR_NAME"
        ;;
    udid)
        echo "$SIMULATOR_UDID"
        ;;
    list)
        shared_simulators list
        ;;
    motion)
        [ -f "${2:-}" ] || { echo "usage: scripts/sim.sh motion <recording.mov>" >&2; exit 64; }
        motion "$2"
        ;;
    screenshot)
        screenshot "${2:-app}"
        ;;
    shots)
        name="${2:-app}"
        ui appearance light
        ui content_size large
        settle
        screenshot "$name.light"
        ui appearance dark
        settle
        screenshot "$name.dark"
        ui appearance light
        ui content_size accessibility-extra-extra-extra-large
        settle
        screenshot "$name.xxxl"
        ui content_size large
        ;;
    appearance)
        ui appearance "${2:?usage: scripts/sim.sh appearance light|dark}"
        settle
        ;;
    content-size)
        ui content_size "${2:?usage: scripts/sim.sh content-size <category>}"
        settle
        ;;
    reset)
        reset_keyboard
        simulator_defaults
        settle
        ;;
    erase)
        if ! is_shared_simulator; then
            echo "erase acts only on a shared simulator, not \"$SIMULATOR_NAME\"" >&2
            exit 1
        fi
        boot_simulator
        xcrun simctl shutdown "$SIMULATOR_UDID"
        xcrun simctl erase "$SIMULATOR_UDID"
        "${BASH_SOURCE[0]}" reset
        ;;
    relaunch)
        boot_simulator
        bundle_id=$(app_bundle_id)
        xcrun simctl terminate "$SIMULATOR_UDID" "$bundle_id" 2> /dev/null || true
        xcrun simctl launch "$SIMULATOR_UDID" "$bundle_id" > /dev/null
        ;;
    log)
        device log show --last "${2:-5}m" --style compact \
            --predicate "process == \"$SCHEME\" AND (subsystem == \"$SUBSYSTEM\" OR messageType >= 16)"
        ;;
    *)
        sed -n '2,29p' "${BASH_SOURCE[0]}" | sed 's/^# \{0,1\}//' >&2
        exit 64
        ;;
esac
