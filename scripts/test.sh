#!/bin/bash
# Runs tests.
#
#   scripts/test.sh          # fast: the package on macOS, no simulator, then the scripts' own
#                            # tests. Seconds.
#   scripts/test.sh sim      # the app scheme on the simulator: package, snapshot, and UI tests;
#                            # in a worktree, on its own simulator after scripts/sim.sh reset
#   scripts/test.sh sim WorkoutStoreTests/WorkoutStoreContainerTests   # -only-testing filter
#   scripts/test.sh sim PlusPlusUITests/LiveWorkoutUITests PlusPlusUITests/RowDragUITests  # several
#
# The package declares a macOS platform so its tests run with `swift test` and no simulator.
# Tests that need UIKit are compiled out there and run in the simulator tier, whose test
# plan includes the package test targets, so `sim` covers the package tests `fast` runs.
#
# Each run prints its times against the budgets in scripts/xcresult.py, and never fails on them.
source "$(dirname "${BASH_SOURCE[0]}")/common.sh"

MODE="${1:-fast}"
ONLY=("${@:2}")

# The last line says how the run went, as "tests ok" does: piped into `tail`, a run's exit status
# is `tail`'s, and the times printed after a failure would otherwise be the last thing read.
failed() {
    echo "tests FAILED ($MODE), exit $1: see above"
    exit "$1"
}

case "$MODE" in
    fast)
        if [ "${#ONLY[@]}" -gt 0 ]; then
            echo "fast runs the whole package; a test filter is for sim: scripts/test.sh sim ${ONLY[*]}" >&2
            exit 64
        fi
        log="$RESULTS/fast.log"
        status=0
        swift test --package-path "$PACKAGE" --disable-xctest --quiet 2>&1 | tee "$log" ||
            status=$?
        xcresult package "$log"
        [ "$status" -eq 0 ] || failed "$status"
        # The scripts' own tests: the night's steps and gates, the PR check's revert guard, the
        # models check, board.sh's readme, the agent records' tally, tidy's choice of unused
        # simulators, device.sh's and run.sh's arguments, the release tag's version, the times'
        # parsing, and the conversation extract's queued messages. Nothing else runs them, CI
        # included, and they need no simulator or network (about 8 s).
        python3 -I "$ROOT/scripts/nightly-tooling-test.py" > "$RESULTS/scripts.log" 2>&1 &&
            python3 -I "$ROOT/scripts/pr-check-test.py" >> "$RESULTS/scripts.log" 2>&1 &&
            python3 -I "$ROOT/scripts/models-test.py" >> "$RESULTS/scripts.log" 2>&1 &&
            python3 -I "$ROOT/scripts/board-test.py" >> "$RESULTS/scripts.log" 2>&1 &&
            python3 -I "$ROOT/scripts/agent-record-test.py" >> "$RESULTS/scripts.log" 2>&1 &&
            python3 -I "$ROOT/scripts/stale-simulators-test.py" >> "$RESULTS/scripts.log" 2>&1 &&
            python3 -I "$ROOT/scripts/device-test.py" >> "$RESULTS/scripts.log" 2>&1 &&
            python3 -I "$ROOT/scripts/run-test.py" >> "$RESULTS/scripts.log" 2>&1 &&
            python3 -I "$ROOT/scripts/tag-version-test.py" >> "$RESULTS/scripts.log" 2>&1 &&
            python3 -I -m doctest "$ROOT/scripts/xcresult.py" >> "$RESULTS/scripts.log" 2>&1 &&
            python3 -I -m doctest "$ROOT/scripts/conversations.py" >> "$RESULTS/scripts.log" 2>&1 ||
            { cat "$RESULTS/scripts.log"; echo "script tests failed" >&2; failed 1; }
        ;;
    sim)
        # zsh leaves an unquoted $VAR whole, so a list of filters can arrive as one argument
        # with spaces, which matches no test.
        for identifier in ${ONLY[@]+"${ONLY[@]}"}; do
            if [[ "$identifier" =~ [[:space:]] ]]; then
                echo "\"$identifier\" has a space: pass each filter as its own argument (zsh doesn't split an unquoted \$VAR; use \${=VAR} or an array)" >&2
                exit 64
            fi
        done
        # Whatever the last session left on the simulator (dark mode, a minimized keyboard) is
        # what the UI tests would see. Only the checkout's own simulator is reset: the reset can
        # reboot, and any other simulator is a person's. The reset creates it on first use.
        if is_own_simulator; then
            "$ROOT/scripts/sim.sh" reset
            # A workout left running keeps its Live Activity through a reboot, and liveactivitiesd
            # launches the app for it, suspended, seconds after boot; XCUITest's first launch
            # then ends that process and can fail on it ("No such process"). Uninstalling ends
            # the process and its activities; the test run installs the app afresh.
            if bundle_id=$(app_bundle_id 2> /dev/null); then
                xcrun simctl uninstall "$SIMULATOR_NAME" "$bundle_id"
            fi
        else
            echo "not resetting \"$SIMULATOR_NAME\": only the checkout's own simulator is reset" >&2
        fi
        only=()
        for identifier in ${ONLY[@]+"${ONLY[@]}"}; do
            only+=(-only-testing:"$identifier")
        done
        status=0
        run_xcodebuild test test ${only[@]+"${only[@]}"} || status=$?
        # The summary also fails a run that executed no tests; xcodebuild's own failure wins.
        if ! xcresult tests "$RESULTS/test.xcresult" && [ "$status" -eq 0 ]; then status=1; fi
        xcresult times "$RESULTS/test.xcresult"
        [ "$status" -eq 0 ] || failed "$status"
        ;;
    *)
        echo "usage: scripts/test.sh [fast|sim] [only-testing-identifier...]" >&2
        exit 64
        ;;
esac
echo "tests ok ($MODE)"
