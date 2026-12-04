#!/bin/bash
# Builds, installs, and launches the app on the simulator, then takes a screenshot.
#
#   scripts/run.sh                    # screenshot to .build/screenshots/app.png
#   scripts/run.sh set-logging        # ...to .build/screenshots/set-logging.png
#   scripts/run.sh --stress [name]    # into the stress workout below; ...stress.png by default
#   scripts/run.sh --stress-started [name]  # the same workout started, on its first exercise
#   PLUSPLUS_SIMULATOR="iPhone 17 Pro" scripts/run.sh
#
# In a worktree the boot waits while too many worktree simulators are booted (see boot_simulator
# in scripts/common.sh), and the simulator stays booted until `scripts/sim.sh shutdown`.
# The screenshot path is printed last so an agent can Read it. Once the app is up,
# scripts/sim.sh drives it (appearance, Dynamic Type, more screenshots, log) without rebuilding.
source "$(dirname "${BASH_SOURCE[0]}")/common.sh"

# The stress workout: content that broke a layout in a round's build on the maintainer's phone
# while the round's own stills, on two or three short names at the default text size, looked
# right. It replaces the simulator's workouts and log, through App/LaunchOptions.swift's seeds.
STRESS=(
    -resetStore YES
    # A long, sentence-like name, as real workouts have.
    -seedName "Upper body push and pull with shoulder prehab and a long stretch"
    # 1. Dumbbell bench press: at this text size the name would fit one line in a row and wraps
    #    as the current exercise, drawn larger (a name drawn at two sizes at once, 2026-11-19;
    #    GrowingName now breaks both where the large one does), and it is first in a superset
    #    (the dot above the start of the rail).
    # 2. Bulgarian split squat: one side at a time, in the superset (numbers that jump between
    #    the sides).
    # 3. Romanian deadlift: three sets with a two-minute rest after each.
    # 4. Side plank: timed, three sets, one side at a time.
    -seedExercises dumbbell-bench-press,bulgarian-split-squat,romanian-deadlift,side-plank
    -seedSuperset 0,1
    # Above the default text size, where names wrap; a launch argument, so it leaves the
    # simulator's own setting as it was.
    -UIPreferredContentSizeCategoryName UICTContentSizeCategoryXXL
)

ARGS=()
case "${1:-}" in
    --stress)
        ARGS=("${STRESS[@]}")
        NAME="${2:-stress}"
        ;;
    --stress-started)
        # Started with no set logged: it opens on the first exercise as current.
        ARGS=("${STRESS[@]}" -seedWorkout 0)
        NAME="${2:-stress-started}"
        ;;
    -*)
        sed -n '2,13p' "${BASH_SOURCE[0]}" | sed 's/^# \{0,1\}//' >&2
        exit 64
        ;;
    *)
        NAME="${1:-app}"
        ;;
esac

"$ROOT/scripts/build.sh" Debug

APP="$DERIVED_DATA/Build/Products/Debug-iphonesimulator/$SCHEME.app"
BUNDLE_ID=$(app_bundle_id)

boot_simulator
xcrun simctl install "$SIMULATOR_NAME" "$APP"
xcrun simctl terminate "$SIMULATOR_NAME" "$BUNDLE_ID" 2> /dev/null || true
xcrun simctl launch "$SIMULATOR_NAME" "$BUNDLE_ID" ${ARGS[@]+"${ARGS[@]}"} > /dev/null

# Give the first frame a moment to settle before capturing.
sleep 2
"$ROOT/scripts/sim.sh" screenshot "$NAME"
