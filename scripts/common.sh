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
# The checkouts share a few permanent simulators, "PlusPlus Shared ...", each held by one checkout
# at a time (scripts/shared-simulators.py says how). SIMULATOR_NAME stays empty until
# boot_simulator borrows one or held_simulator finds the one this checkout has, so a script that
# does neither reaches none. PLUSPLUS_SIMULATOR names another: a person's, which the scripts never
# reset or erase, or one borrowed with `scripts/sim.sh borrow`.
SIMULATOR_NAME="${PLUSPLUS_SIMULATOR:-}"
SIMULATOR_UDID=
# What run_xcodebuild builds for, when it isn't that simulator: scripts/device.sh sets it to any
# iPhone.
DESTINATION=

shared_simulators() {
    python3 -I "$ROOT/scripts/shared-simulators.py" "$ROOT" "$@"
}

# Runs a command that compiles in one of the build slots the checkouts share, waiting for one.
build_slot() {
    python3 -I "$ROOT/scripts/build-slots.py" "$ROOT" "$@"
}

mkdir -p "$DERIVED_DATA" "$RESULTS"

beautify() {
    if command -v xcbeautify > /dev/null; then
        xcbeautify --quieter --disable-colored-output --disable-logging
    else
        cat
    fi
}

# Whether the scripts are on a shared simulator, the only kind they reset or erase. Before one is
# borrowed or looked up the name is empty, which means a shared iPhone.
is_shared_simulator() {
    [[ -z "$SIMULATOR_NAME" || "$SIMULATOR_NAME" == "PlusPlus Shared "* ]]
}

# Points the scripts at the simulator this checkout holds and counts as a use of it. Fails when it
# holds none, or another checkout took it over: what is on that one's screen is not this one's.
# A person's simulator needs no holding.
held_simulator() {
    local held
    held=$(shared_simulators held ${SIMULATOR_NAME:+"$SIMULATOR_NAME"}) || return 1
    read -r SIMULATOR_UDID SIMULATOR_NAME <<< "$held"
}

# Borrows a shared simulator, waiting while all are in use, boots it, and points the scripts at it:
# the one PLUSPLUS_SIMULATOR names, or one of the device type given, or an iPhone. One this
# checkout did not already hold is put back to the defaults first. A person's is only booted.
#
#   boot_simulator [device type]
boot_simulator() {
    if ! is_shared_simulator; then
        held_simulator || return 1
        xcrun simctl bootstatus "$SIMULATOR_UDID" -b > /dev/null
        return
    fi
    local claimed state age wanted="${1:-$SIMULATOR_NAME}"
    claimed=$(shared_simulators claim ${wanted:+"$wanted"}) || return
    read -r SIMULATOR_UDID state age SIMULATOR_NAME <<< "$claimed"
    [ "$state" = Booted ] || boot_shut_down_simulator || return 1
    xcrun simctl bootstatus "$SIMULATOR_UDID" > /dev/null
    if [ "$age" = new ]; then
        clean_simulator || return 1
        shared_simulators cleaned "$SIMULATOR_NAME"
    fi
}

boot_shut_down_simulator() {
    # Reduce Motion, Bold Text, and the like, which agents set with `defaults write`. A person's
    # simulator keeps its own.
    ! is_shared_simulator || rm -f "$(simulator_preferences)/com.apple.Accessibility.plist"
    keyboard_minimization_off ||
        echo "could not turn off keyboard minimization on \"$SIMULATOR_NAME\"; booting it as it is" >&2
    xcrun simctl boot "$SIMULATOR_UDID"
}

# Takes the last holder's apps, with their data and permissions, and its settings off the booted
# simulator. A Health sample or a photo it left stays; `scripts/sim.sh erase` clears those.
clean_simulator() {
    local bundle_id bundle_ids
    # Read first, so a failure stops here and the simulator still counts as uncleaned.
    bundle_ids=$(xcrun simctl listapps "$SIMULATOR_UDID" | python3 -I -c '
import plistlib, subprocess, sys
# simctl prints an old-style property list, which only plutil reads.
xml = subprocess.run(["plutil", "-convert", "xml1", "-o", "-", "-"], input=sys.stdin.buffer.read(),
                     capture_output=True, check=True).stdout
for bundle_id, app in plistlib.loads(xml).items():
    if app.get("ApplicationType") == "User":
        print(bundle_id)
') || return 1
    for bundle_id in $bundle_ids; do
        xcrun simctl uninstall "$SIMULATOR_UDID" "$bundle_id" || return 1
    done
    simulator_defaults
}

# Puts the booted simulator's settings back. A Watch has none of these.
simulator_defaults() {
    [[ "$SIMULATOR_NAME" != *Watch* ]] || return 0
    xcrun simctl ui "$SIMULATOR_UDID" appearance light
    xcrun simctl ui "$SIMULATOR_UDID" content_size large
    xcrun simctl ui "$SIMULATOR_UDID" increase_contrast disabled
    xcrun simctl status_bar "$SIMULATOR_UDID" clear
}

# Reboots the simulator with keyboard minimization off.
reboot_simulator() {
    xcrun simctl shutdown "$SIMULATOR_UDID"
    boot_shut_down_simulator || return 1
    xcrun simctl bootstatus "$SIMULATOR_UDID" > /dev/null
}

# A hardware key event (`axe type` and a UI test's key presses send them) turns the keyboard's
# automatic minimization on, and the software keyboard stays minimized until the device boots
# with it off (#47; one `axe type` did it on 2026-12-09). A booted device keeps the setting in memory and writes it back over its
# file, so it is written on disk while the device is shut down, which needs no reboot when it is.
KEYBOARD_PREFERENCES="com.apple.keyboard.preferences"
KEYBOARD_MINIMIZATION="AutomaticMinimizationEnabled"

simulator_preferences() {
    xcrun simctl list devices --json | python3 -c '
import json, sys
paths = [d["dataPath"] for ds in json.load(sys.stdin)["devices"].values() for d in ds
         if d["udid"] == sys.argv[1]]
if len(paths) != 1:
    sys.exit(f"no simulator {sys.argv[1]}")
print(paths[0] + "/Library/Preferences")
' "$SIMULATOR_UDID"
}

# For a shut-down simulator.
keyboard_minimization_off() {
    local prefs
    prefs=$(simulator_preferences) || return 1
    mkdir -p "$prefs"
    prefs="$prefs/$KEYBOARD_PREFERENCES.plist"
    [ -f "$prefs" ] || plutil -create binary1 "$prefs"
    plutil -replace "$KEYBOARD_MINIMIZATION" -bool NO "$prefs"
}

# Whether the booted simulator has keyboard minimization off; an unset key counts as on.
keyboard_minimization_is_off() {
    [ "$(xcrun simctl spawn "$SIMULATOR_UDID" defaults read "$KEYBOARD_PREFERENCES" "$KEYBOARD_MINIMIZATION" 2> /dev/null)" = 0 ]
}

# Compact summaries of a result bundle; see scripts/xcresult.py.
xcresult() {
    python3 "$ROOT/scripts/xcresult.py" "$@"
}

# Runs xcodebuild with the shared flags, a result bundle at .build/results/<name>.xcresult, and its
# whole output, every compiler call in it (scripts/analyze.sh reads them), at <name>.log beside it.
# On failure, prints one line per diagnostic from the bundle and returns xcodebuild's status.
# It waits for a build slot, and returns 75 with nothing run when none comes free.
# PLUSPLUS_NO_BUILD_SLOT=1 before a call that compiles nothing skips the wait.
#
#   run_xcodebuild <name> <action> [xcodebuild args...]
run_xcodebuild() {
    local bundle="$RESULTS/$1.xcresult" log="$RESULTS/$1.log"
    shift
    rm -rf "$bundle"
    local status=0
    # No 2>&1: build_slot already joins xcodebuild's errors to its output, and what is left is the
    # wait for a slot, which beautify would drop.
    build_slot xcodebuild "$@" \
        -project "$PROJECT" \
        -scheme "$SCHEME" \
        -destination "${DESTINATION:-platform=iOS Simulator,name=$SIMULATOR_NAME}" \
        -derivedDataPath "$DERIVED_DATA" \
        -resultBundlePath "$bundle" \
        -skipPackagePluginValidation \
        -skipMacroValidation \
        -disableAutomaticPackageResolution \
        -onlyUsePackageVersionsFromResolvedFile |
        tee "$log" | beautify || status=$?
    [ "$status" -ne 75 ] || return 75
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
