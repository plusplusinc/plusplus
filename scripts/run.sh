#!/bin/bash
# Builds, installs, and launches the app on the simulator, then takes a screenshot.
#
#   scripts/run.sh                    # screenshot to .build/screenshots/app.png
#   scripts/run.sh set-logging        # ...to .build/screenshots/set-logging.png
#   scripts/run.sh seeded -resetStore YES -seedExercises plank  # a name, then launch arguments
#   scripts/run.sh --stress [name]    # into the stress workout below; ...stress.png by default
#   scripts/run.sh --stress-started [name]  # the same workout started, on its first exercise
#   scripts/run.sh --soon ...         # any of these, giving up after 30 s with no simulator free
#   PLUSPLUS_SIMULATOR="iPhone 17 Pro" scripts/run.sh
#
# It borrows a shared simulator, waiting while all are in use, and holds it until
# `scripts/sim.sh shutdown` (see scripts/shared-simulators.py).
# The screenshot path is printed last so an agent can Read it. Once the app is up,
# scripts/sim.sh drives it (appearance, Dynamic Type, more screenshots, log) without rebuilding.
# The stress workout leaves the simulator's text size at XXL; `scripts/sim.sh reset` puts it back.
source "$(dirname "${BASH_SOURCE[0]}")/common.sh"

# The stress workout: content that broke a layout in a round's build on the maintainer's phone
# while the round's own stills, on two or three short names at the default text size, looked
# right. It replaces the simulator's workouts and log, through App/LaunchOptions.swift's seeds.
STRESS=(
    -resetStore YES
    # A long, sentence-like name, as real workouts have.
    -seedName "Upper body push and pull with shoulder prehab and a long stretch"
    # 1. Dumbbell bench press: at XXL the name would fit one line in a row and wraps as the
    #    current exercise, drawn larger (a name drawn at two sizes at once), and it is first in
    #    a superset (the dot above the start of the rail).
    # 2. Bulgarian split squat: one side at a time, in the superset (numbers that jump between
    #    the sides).
    # 3. Romanian deadlift: three sets with a two-minute rest after each.
    # 4. Side plank: timed, three sets, one side at a time, for 18m 20s (a time past ten minutes,
    #    too long for a control that fit 30s and 1m), which makes its automatic rest 10m.
    -seedExercises dumbbell-bench-press,bulgarian-split-squat,romanian-deadlift,side-plank
    -seedSuperset 0,1
    -seedTime 1100
)
# One step above the default, where looks are also checked. The simulator's own setting, not a
# launch argument, so `scripts/sim.sh shots`, `content-size`, and `relaunch` still change or keep
# it.
STRESS_TEXT_SIZE=extra-large

usage() {
    sed -n '2,/^[^#]/{/^#/p;}' "${BASH_SOURCE[0]}" | sed 's/^# \{0,1\}//' >&2
    exit 64
}

ARGS=()
TEXT_SIZE=
# A flag, since an agent's allowed commands match by how they start, which a variable set in front
# of the command would change.
if [ "${1:-}" = --soon ]; then
    export PLUSPLUS_SIM_WAIT_SECONDS=30
    shift
fi
case "${1:-}" in
    --stress | --stress-started)
        [ $# -le 2 ] && [[ "${2:-}" != -* ]] || usage
        ARGS=("${STRESS[@]}")
        TEXT_SIZE=$STRESS_TEXT_SIZE
        NAME="${2:-${1#--}}"
        # Started with no set logged: it opens on the first exercise as current.
        [ "$1" = --stress ] || ARGS+=(-seedLiveWorkout 0)
        ;;
    -*)
        usage
        ;;
    *)
        NAME="${1:-app}"
        [ $# -eq 0 ] || shift
        # What follows the name goes to the app as its launch arguments (App/LaunchOptions.swift),
        # which start with one dash. Two dashes is a flag of this script's in the wrong place.
        [ $# -eq 0 ] || [[ "$1" == -[!-]* ]] || usage
        for argument in "$@"; do
            [[ "$argument" != --* ]] || usage
        done
        ARGS=("$@")
        ;;
esac

"$ROOT/scripts/build.sh" Debug

APP="$DERIVED_DATA/Build/Products/Debug-iphonesimulator/$SCHEME.app"
BUNDLE_ID=$(app_bundle_id)

boot_simulator
if [ -n "$TEXT_SIZE" ]; then
    "$ROOT/scripts/sim.sh" content-size "$TEXT_SIZE"
fi
xcrun simctl install "$SIMULATOR_UDID" "$APP"
xcrun simctl terminate "$SIMULATOR_UDID" "$BUNDLE_ID" 2> /dev/null || true
xcrun simctl launch "$SIMULATOR_UDID" "$BUNDLE_ID" ${ARGS[@]+"${ARGS[@]}"} > /dev/null

# Give the first frame a moment to settle before capturing.
sleep 2
"$ROOT/scripts/sim.sh" screenshot "$NAME"
