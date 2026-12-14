#!/bin/bash
# Shared setup for the scripts in this directory. Source it; do not run it.
#
# Builds funnel through a fixed derived-data path (.build/DerivedData for the simulator,
# .build/device for scripts/device.sh) so incremental builds stay warm across invocations, and
# through xcbeautify (when installed) so a reader gets a few hundred bytes of diagnostics instead
# of kilobytes of compiler invocations.
set -euo pipefail

ROOT=$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)
PROJECT="$ROOT/PlusPlus.xcodeproj"
SCHEME="PlusPlus"
PACKAGE="$ROOT/Packages"
DERIVED_DATA="$ROOT/.build/DerivedData"
RESULTS="$ROOT/.build/results"
# Each checkout, the main one and each linked worktree, builds and tests on a simulator of its
# own, "PlusPlus <folder>", so two never share an app, its data, or its settings.
# ensure_simulator creates it on first use and records it in the clone's shared git directory,
# and scripts/tidy.sh deletes a worktree's with the worktree, after one removed by hand, or once
# it has sat unused for a day (ensure_simulator creates it again on the worktree's next run).
# scripts/test.sh resets, and scripts/sim.sh erases, only the checkout's own simulator, so a
# script that leaves out PLUSPLUS_SIMULATOR never reaches a person's. A checkout's extras,
# "PlusPlus <folder> <label>", are the other devices `scripts/sim.sh create` makes for it (a
# narrow phone, a Watch); they are its by name, and tidy deletes them with its own.

#   worktree_simulator <worktree path>
worktree_simulator() {
    echo "PlusPlus $(basename "$1")"
}

OWN_SIMULATOR=$(worktree_simulator "$ROOT")
SIMULATOR_NAME="${PLUSPLUS_SIMULATOR:-$OWN_SIMULATOR}"
DESTINATION="platform=iOS Simulator,name=$SIMULATOR_NAME"

mkdir -p "$DERIVED_DATA" "$RESULTS"

beautify() {
    if command -v xcbeautify > /dev/null; then
        xcbeautify --quieter --disable-colored-output --disable-logging
    else
        cat
    fi
}

# Prints "<udid> <state>" of the one simulator with this name, nothing when there is none, and
# fails when the name matches more than one, since acting on the wrong one could hit a person's.
#
#   simulator_udid <name>
simulator_udid() {
    xcrun simctl list devices --json | python3 -c '
import json, sys
matches = [d for ds in json.load(sys.stdin)["devices"].values() for d in ds
           if d["name"] == sys.argv[1]]
if len(matches) > 1:
    sys.exit(f"{len(matches)} simulators are named {sys.argv[1]!r}; delete or rename the extras with xcrun simctl")
for d in matches:
    print(d["udid"], d["state"])
' "$1"
}

# Prints "<udid>\t<state>\t<name>" for a checkout's own simulator, when exactly one has its name,
# and for each of its extras, "<own name> <label>". A simulator another worktree's record claims
# by a longer name (a worktree "topic two" beside "topic") is that worktree's, never an extra.
#
#   checkout_simulators <own simulator name>
checkout_simulators() {
    xcrun simctl list devices --json | python3 -c '
import json, os, sys
own, records = sys.argv[1], sys.argv[2]
folder = own.removeprefix("PlusPlus ")
longer = [f"PlusPlus {r}" for r in (os.listdir(records) if os.path.isdir(records) else [])
          if len(r) > len(folder)]
devices = [d for ds in json.load(sys.stdin)["devices"].values() for d in ds]
mine = [d for d in devices if d["name"] == own]
extras = [d for d in devices if d["name"].startswith(own + " ")
          and not any(d["name"] == o or d["name"].startswith(o + " ") for o in longer)]
for d in (mine if len(mine) == 1 else []) + extras:
    print(d["udid"], d["state"], d["name"], sep="\t")
' "$1" "$(simulator_records)"
}

# Whether the scripts are pointed at the checkout's own simulator, the only one they reset or
# erase; false when PLUSPLUS_SIMULATOR names another.
is_own_simulator() {
    [ "$SIMULATOR_NAME" = "$OWN_SIMULATOR" ]
}

# Each worktree simulator has a record, "<git common dir>/plusplus-simulators/<worktree>", whose
# modification time is the last time a script used it: `scripts/sim.sh list` reads it as idle
# time, and scripts/tidy.sh shuts down one idle too long and deletes one unused for a day.
simulator_records() {
    echo "$(git -C "$ROOT" rev-parse --path-format=absolute --git-common-dir)/plusplus-simulators"
}

mark_simulator_used() {
    # A run on one of the checkout's extras is a use too.
    is_own_simulator || [[ "$SIMULATOR_NAME" == "$OWN_SIMULATOR "* ]] || return 0
    local records
    records=$(simulator_records)
    mkdir -p "$records" && touch "$records/$(basename "$ROOT")"
}

# How many worktree simulators may be booted at once. Each takes about 2 GB and some 250
# processes; four at once filled a 48 GB Mac and most of its swap (2026-11-01). A simulator named by
# PLUSPLUS_SIMULATOR never counts and never waits. Override with PLUSPLUS_MAX_BOOTED_SIMS in the
# environment (`env` in .claude/settings.local.json reaches every agent).
MAX_BOOTED_SIMS="${PLUSPLUS_MAX_BOOTED_SIMS:-2}"
# How long a boot waits for a free place before it gives up, short enough to finish inside an
# agent's 10-minute command limit with a build before it.
BOOT_WAIT_SECONDS="${PLUSPLUS_SIM_WAIT_SECONDS:-300}"

# Prints "<name>\t<udid>\t<idle seconds>\t<worktree path or ->" for each booted worktree
# simulator: one with a record, so a person's never shows. With `extras`, each booted extra of
# one shows too, idle as long as its worktree's record; the boot limit leaves them out.
#
#   booted_worktree_simulators [extras]
booted_worktree_simulators() {
    local records
    records=$(simulator_records)
    xcrun simctl list devices booted --json | python3 -c '
import json, os, subprocess, sys, time
records, root, extras = sys.argv[1], sys.argv[2], sys.argv[3] == "extras"
worktrees = {}
out = subprocess.run(["git", "-C", root, "worktree", "list", "--porcelain"],
                     capture_output=True, text=True).stdout
for line in out.splitlines():
    if line.startswith("worktree "):
        path = line[len("worktree "):]
        worktrees[os.path.basename(path)] = path
names = set(os.listdir(records)) if os.path.isdir(records) else set()
for ds in json.load(sys.stdin)["devices"].values():
    for d in ds:
        owner = d["name"].removeprefix("PlusPlus ")
        if extras and owner not in names:
            # An extra belongs to its longest-named owner: "topic two wide" to "topic two".
            owner = max((n for n in names if owner.startswith(n + " ")), key=len, default=owner)
        if d["state"] != "Booted" or owner == d["name"] or owner not in names:
            continue
        idle = int(time.time() - os.path.getmtime(os.path.join(records, owner)))
        print(d["name"], d["udid"], idle, worktrees.get(owner, "-"), sep="\t")
' "$records" "$ROOT" "${1:-}"
}

# Boots the simulator the scripts point at and waits until it is ready. The worktree's own boots
# only while fewer than $MAX_BOOTED_SIMS worktree simulators are booted, else it waits for one to
# shut down, and after $BOOT_WAIT_SECONDS fails, naming the holders. It never shuts down another
# worktree's simulator: that one's agent may be mid-run. A lock makes the count and the boot one
# step, so two worktrees starting together cannot both take the last place.
boot_simulator() {
    if ! is_own_simulator; then
        mark_simulator_used
        xcrun simctl bootstatus "$SIMULATOR_NAME" -b > /dev/null
        return
    fi
    ensure_simulator
    mark_simulator_used
    local udid state
    read -r udid state < <(simulator_udid "$SIMULATOR_NAME")
    [ "$state" = Booted ] && return 0
    local deadline=$((SECONDS + BOOT_WAIT_SECONDS)) told=0 holders
    while :; do
        if locked_boot_step "$udid" boot; then
            break
        elif [ $? -ne 75 ]; then
            echo "could not boot \"$SIMULATOR_NAME\" ($udid)" >&2
            return 1
        fi
        # A leftover past its idle limit makes way; a simulator in use never does.
        local name idle_udid freed=0
        while IFS=$'\t' read -r name idle_udid; do
            echo "shutting down \"$name\", idle over $((IDLE_SHUTDOWN_SECONDS / 60))m" >&2
            xcrun simctl shutdown "$idle_udid" && freed=1
        done < <(idle_worktree_simulators)
        [ "$freed" -eq 1 ] && continue
        holders=$(booted_worktree_simulators | awk -F'\t' '{ printf "  %s, idle %dm\n", $1, $3 / 60 }')
        if [ "$SECONDS" -ge "$deadline" ]; then
            printf '%s\n%s\n%s\n' \
                "$MAX_BOOTED_SIMS worktree simulators are still booted after ${BOOT_WAIT_SECONDS}s:" \
                "$holders" \
                "Run this command again later; never shut down another worktree's simulator. scripts/sim.sh list shows them." >&2
            return 75
        fi
        if [ "$told" -eq 0 ]; then
            printf '%s\n%s\n' "waiting for a free simulator place (limit $MAX_BOOTED_SIMS, PLUSPLUS_MAX_BOOTED_SIMS):" "$holders" >&2
            told=1
        fi
        # Waiting on another agent's simulator, which only that agent's own shutdown frees; no
        # event announces it, so look again every 15 seconds.
        sleep 15
    done
    xcrun simctl bootstatus "$udid" > /dev/null
}

# Boots the worktree's own simulator as one step under the boot lock, with keyboard minimization
# off. `boot` takes a place only while fewer than $MAX_BOOTED_SIMS worktree simulators are booted,
# else exits 75; `reboot` shuts the booted simulator down first and keeps its place: on
# 2026-11-25 another worktree booted in the gap between a reset's shutdown and boot, and the reset
# failed with 75. lockf holds a kernel lock that dies with the process, so a killed boot leaves
# none.
#
#   locked_boot_step <udid> boot|reboot
locked_boot_step() {
    mark_simulator_used
    lockf -k "$(simulator_records)/.boot.lock" bash -c '
        source "$1/scripts/common.sh"
        if [ "$3" = reboot ]; then
            xcrun simctl shutdown "$2"
        else
            [ "$(booted_worktree_simulators | grep -c .)" -lt "$MAX_BOOTED_SIMS" ] || exit 75
        fi
        keyboard_minimization_off "$2" ||
            echo "could not turn off keyboard minimization on \"$SIMULATOR_NAME\"; booting it as it is" >&2
        xcrun simctl boot "$2" 2> /dev/null || [ "$(simulator_udid "$SIMULATOR_NAME" | cut -d" " -f2)" = Booted ]
    ' _ "$ROOT" "$1" "$2"
}

# Reboots the booted simulator with keyboard minimization off.
reboot_simulator() {
    local udid state
    read -r udid state < <(simulator_udid "$SIMULATOR_NAME")
    if is_own_simulator; then
        locked_boot_step "$udid" reboot || {
            echo "could not reboot \"$SIMULATOR_NAME\" ($udid); if it is shut down, the next script boots it" >&2
            return 1
        }
    else
        xcrun simctl shutdown "$udid"
        keyboard_minimization_off "$udid" ||
            echo "could not turn off keyboard minimization on \"$SIMULATOR_NAME\"; booting it as it is" >&2
        xcrun simctl boot "$udid"
    fi
    xcrun simctl bootstatus "$udid" > /dev/null
}

# A hardware key event (`axe type` and a UI test's key presses send them) turns the keyboard's
# automatic minimization on, and the software keyboard stays minimized until the device boots
# with it off (#47; one `axe type` did it on 2026-12-09). A booted device keeps the setting in memory and writes it back over its
# file, so it is written on disk while the device is shut down, which needs no reboot when it is.
KEYBOARD_PREFERENCES="com.apple.keyboard.preferences"
KEYBOARD_MINIMIZATION="AutomaticMinimizationEnabled"

#   keyboard_minimization_off <udid of a shut-down simulator>
keyboard_minimization_off() {
    local data prefs
    data=$(xcrun simctl list devices --json | python3 -c '
import json, sys
paths = [d["dataPath"] for ds in json.load(sys.stdin)["devices"].values() for d in ds
         if d["udid"] == sys.argv[1]]
if len(paths) != 1:
    sys.exit(f"no simulator {sys.argv[1]}")
print(paths[0])
' "$1") || return 1
    prefs="$data/Library/Preferences"
    mkdir -p "$prefs"
    prefs="$prefs/$KEYBOARD_PREFERENCES.plist"
    [ -f "$prefs" ] || plutil -create binary1 "$prefs"
    plutil -replace "$KEYBOARD_MINIMIZATION" -bool NO "$prefs"
}

# Whether the booted simulator has keyboard minimization off; an unset key counts as on.
keyboard_minimization_is_off() {
    [ "$(xcrun simctl spawn "$SIMULATOR_NAME" defaults read "$KEYBOARD_PREFERENCES" "$KEYBOARD_MINIMIZATION" 2> /dev/null)" = 0 ]
}

# A worktree simulator no script has used for this long is left over from an agent that ended
# without `scripts/sim.sh shutdown`.
IDLE_SHUTDOWN_SECONDS=$((${PLUSPLUS_SIM_IDLE_MINUTES:-30} * 60))

# Prints the name and udid of each booted worktree simulator, extras included, idle longer than
# that, with no xcodebuild running in its worktree (a long test run touches the record only as it
# starts).
idle_worktree_simulators() {
    local name udid idle path
    while IFS=$'\t' read -r name udid idle path; do
        [ "$idle" -gt "$IDLE_SHUTDOWN_SECONDS" ] || continue
        [ "$path" != - ] && pgrep -qf "xcodebuild.*$path/" && continue
        printf '%s\t%s\n' "$name" "$udid"
    done < <(booted_worktree_simulators extras)
}

# A worktree simulator no script has used for this long is deleted, though its worktree stays: a
# used one takes 2 to 4 GB, and a worktree often outlives its use of the simulator by days, while
# its PR waits or its session sits open. On 2026-11-15 the Mac held 13 PlusPlus simulators, about
# 32 GB, most for worktrees no script had run in for days.
DELETE_IDLE_SECONDS=$((${PLUSPLUS_SIM_DELETE_HOURS:-24} * 3600))

# Prints "<worktree>\t<idle seconds>" for each worktree simulator to delete for that; see
# scripts/stale-simulators.py for which.
stale_worktree_simulators() {
    python3 -I "$ROOT/scripts/stale-simulators.py" "$(simulator_records)" "$ROOT" "$DELETE_IDLE_SECONDS"
}

# Shuts down the checkout's own simulator and its extras, those that are booted. Never any other:
# another worktree's agent may be mid-run, and any other is a person's.
shutdown_own_simulator() {
    if ! is_own_simulator; then
        echo "shutdown acts only on the checkout's own simulator, not \"$SIMULATOR_NAME\"" >&2
        return 1
    fi
    local udid state name
    while IFS=$'\t' read -r udid state name; do
        [ "$state" = Booted ] || continue
        xcrun simctl shutdown "$udid"
        echo "shut down \"$name\""
    done < <(checkout_simulators "$OWN_SIMULATOR")
}

# Creates the checkout's own simulator, an iPhone 17 on the newest installed iOS runtime that runs
# it (a beta runtime can carry only a new device), and replaces one left on an older runtime, so
# every run uses the newest iOS. Does nothing for any other simulator; to try an older iOS, name
# one with PLUSPLUS_SIMULATOR.
ensure_simulator() {
    is_own_simulator || return 0
    # The record outlives the worktree, so scripts/tidy.sh can delete the simulator of a worktree
    # removed with `git worktree remove`.
    mark_simulator_used
    local plan
    plan=$(xcrun simctl list --json devices runtimes | python3 -c '
import json, sys
name = sys.argv[1]
device_type = "com.apple.CoreSimulator.SimDeviceType.iPhone-17"
data = json.load(sys.stdin)
runtimes = [r for r in data["runtimes"] if r["platform"] == "iOS" and r["isAvailable"]
            and any(t["identifier"] == device_type for t in r["supportedDeviceTypes"])]
if not runtimes:
    sys.exit(f"no installed iOS runtime runs {device_type}; install one in Xcode > Settings > Components")
newest = max(runtimes, key=lambda r: [int(p) for p in r["version"].split(".")])
existing = [(runtime, d) for runtime, ds in data["devices"].items() for d in ds if d["name"] == name]
if any(runtime == newest["identifier"] for runtime, _ in existing):
    sys.exit()
old = " ".join(d["udid"] for _, d in existing) or "-"
print(device_type, newest["identifier"], old)
' "$SIMULATOR_NAME") || return 1
    [ -n "$plan" ] || return 0
    local device_type runtime old udid
    read -r device_type runtime old <<< "$plan"
    if [ "$old" != - ]; then
        for udid in $old; do
            echo "replacing simulator \"$SIMULATOR_NAME\" ($udid) with one on $runtime" >&2
            xcrun simctl shutdown "$udid" 2> /dev/null || true
            xcrun simctl delete "$udid"
        done
    else
        echo "creating simulator \"$SIMULATOR_NAME\" ($device_type, $runtime)" >&2
    fi
    xcrun simctl create "$SIMULATOR_NAME" "$device_type" "$runtime" > /dev/null
}

# Compact summaries of a result bundle; see scripts/xcresult.py.
xcresult() {
    python3 "$ROOT/scripts/xcresult.py" "$@"
}

# Runs xcodebuild with the shared flags and a result bundle at .build/results/<name>.xcresult.
# On failure, prints one line per diagnostic from the bundle and returns xcodebuild's status.
#
#   run_xcodebuild <name> <action> [xcodebuild args...]
run_xcodebuild() {
    local bundle="$RESULTS/$1.xcresult"
    shift
    rm -rf "$bundle"
    local status=0
    xcodebuild "$@" \
        -project "$PROJECT" \
        -scheme "$SCHEME" \
        -destination "$DESTINATION" \
        -derivedDataPath "$DERIVED_DATA" \
        -resultBundlePath "$bundle" \
        -skipPackagePluginValidation \
        -skipMacroValidation \
        -disableAutomaticPackageResolution \
        -onlyUsePackageVersionsFromResolvedFile \
        2>&1 | beautify || status=$?
    if [ "$status" -ne 0 ]; then
        echo "--- xcodebuild $1 failed (exit $status) ---"
        xcresult build "$bundle"
    fi
    return "$status"
}

# The bundle identifier of a built app, by default the last Debug simulator build, read from the
# built product so the scripts never hard-code it. Fails when nothing has been built yet.
#
#   app_bundle_id [path/to/PlusPlus.app]
app_bundle_id() {
    local plist="${1:-$DERIVED_DATA/Build/Products/Debug-iphonesimulator/$SCHEME.app}/Info.plist"
    if [ ! -f "$plist" ]; then
        echo "no built app at $plist; build it first, as scripts/run.sh does" >&2
        return 1
    fi
    plutil -extract CFBundleIdentifier raw -o - "$plist"
}
