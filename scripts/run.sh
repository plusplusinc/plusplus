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
# The screenshot path is printed last so an agent can Read it. When the app isn't running with the
# arguments it was launched with, or the screenshot shows no app, it exits 1 saying why instead.
# Once the app is up, scripts/sim.sh drives it (appearance, Dynamic Type, more screenshots, log)
# without rebuilding.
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
# Above the default, where names wrap. The simulator's own setting, not a launch argument, so
# `scripts/sim.sh shots`, `content-size`, and `relaunch` still change or keep it.
STRESS_TEXT_SIZE=extra-extra-large

usage() {
    sed -n '2,/^[^#]/{/^#/p;}' "${BASH_SOURCE[0]}" | sed 's/^# \{0,1\}//' >&2
    exit 64
}

# Whether the process is the app, with exactly ARGS. A simulator's processes are the Mac's own, so
# `ps` sees them; the app launched by anything but this script has no arguments.
runs_as_launched() {
    [[ "$(ps -ww -o args= -p "$1")" == *"/$SCHEME${ARGS[*]+ ${ARGS[*]}}" ]]
}

# Whether a screenshot shows no app: one flat color, or that and a spinner. Between the status bar
# and the home indicator, whatever differs from the commonest color fits a box under a third of the
# screen each way. The box and not the color, since Void's true black is a real screen, whose bar
# and text reach across it.
shows_no_app() {
    local bitmap="$ROOT/.build/screenshots/.checked.bmp" status=0
    sips -s format bmp "$1" --out "$bitmap" > /dev/null
    python3 -I -c '
import collections, struct, sys
data = open(sys.argv[1], "rb").read()
start, = struct.unpack_from("<I", data, 10)
width, height, _, bits = struct.unpack_from("<iiHH", data, 18)
# sips writes the rows from the top, which a negative height says; each fills whole 4-byte words.
row, pixel, tall = (width * bits + 31) // 32 * 4, bits // 8, -height
colors = {}
for y in range(tall * 7 // 100, tall * 96 // 100, 3):
    at = start + y * row
    for x in range(0, width, 3):
        colors[x, y] = data[at + x * pixel:at + x * pixel + 3]
common = collections.Counter(colors.values()).most_common(1)[0][0]
other = {c for c in set(colors.values()) if max(abs(a - b) for a, b in zip(c, common)) > 16}
drawn = [at for at, color in colors.items() if color in other]
spans = [max(axis) - min(axis) for axis in zip(*drawn)] or [0, 0]
sys.exit(0 if spans[0] < width / 3 and spans[1] < tall / 3 else 3)
' "$bitmap" || status=$?
    rm -f "$bitmap"
    # 3 is a screen with an app on it; anything else is a picture that could not be read.
    [ "$status" = 0 ] || [ "$status" = 3 ] || echo "could not check $1" >&2
    [ "$status" != 3 ]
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
        [ "$1" = --stress ] || ARGS+=(-seedWorkout 0)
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
# With a workout in progress, the install ends its Live Activity, and the system asks for the app to
# be opened to tell it so. Just after a boot that waits its turn long enough for `terminate` to find
# nothing, then starts the app, and `launch` only fronts a running app, dropping the arguments
# (its --terminate-running-process loses the same race). Opens are handled in order, so once a
# launch of our own returns, the system's is behind us.
if [ ${#ARGS[@]} -gt 0 ]; then
    xcrun simctl launch "$SIMULATOR_UDID" "$BUNDLE_ID" > /dev/null
fi
xcrun simctl terminate "$SIMULATOR_UDID" "$BUNDLE_ID" 2> /dev/null || true
LAUNCHED=$(xcrun simctl launch "$SIMULATOR_UDID" "$BUNDLE_ID" ${ARGS[@]+"${ARGS[@]}"})
PID=${LAUNCHED##* }

# Give the first frame a moment to settle before capturing.
sleep 2
SHOT=$("$ROOT/scripts/sim.sh" screenshot "$NAME")
# After the capture, so an app that quit before it is caught too: when SpringBoard crashes, the app
# goes with it a second or two later, and the home screen comes back.
if ! runs_as_launched "$PID"; then
    echo "the app isn't running with the arguments it was launched with, so $SHOT isn't what was" \
        "asked for; process $PID is: $(ps -ww -o args= -p "$PID" || echo gone)" >&2
    exit 1
fi
if shows_no_app "$SHOT"; then
    echo "$SHOT is blank or only a spinner, not the app" >&2
    exit 1
fi
echo "$SHOT"
