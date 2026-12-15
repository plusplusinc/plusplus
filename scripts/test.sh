#!/bin/bash
# Runs tests.
#
#   scripts/test.sh          # fast: the package on macOS, no simulator, beside the scripts' own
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

# The scripts' own tests, into $logs: every scripts/*-test.py (the night's steps and gates, the
# PR check's revert guard, the models check, board.sh's readme, the agent records' tally, tidy's
# choice of unused simulators, device.sh's and run.sh's arguments, the release tag's version)
# and the doctests of the times' parsing and the conversation extract. Nothing else runs them,
# CI included, and they need no simulator or network. One after another they took over a
# minute, most of it the git and shell scripts each test starts, so each file's tests are dealt
# into groups of about six that run side by side, a process a core, beside the package's tests.
# A group's output is its log, <name>.log, or <name>.failed when it fails. Fails only when the
# tests could not be listed or started, saying why in $logs/groups.
script_tests() {
    touch "$logs/started"
    # A line a group: its log's name, then python3's arguments. The biggest files go first, so
    # the last groups to start are short.
    python3 -I -c '
import importlib.util, shlex, sys, unittest
def ids(tests):
    for test in tests:
        yield from ids(test) if isinstance(test, unittest.TestSuite) else [test.id().split(".", 1)[1]]
files = []
for path in sys.argv[1:]:
    spec = importlib.util.spec_from_file_location("listed", path)
    module = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(module)
    files.append((path, list(ids(unittest.defaultTestLoader.loadTestsFromModule(module)))))
for path, names in sorted(files, key=lambda f: -len(f[1])):
    name, groups = path.rsplit("/", 1)[-1], -(-len(names) // 6)
    for group in range(groups):
        print(shlex.quote(f"{name}.{group}"), shlex.quote(path), *names[group::groups])
' "$ROOT"/scripts/*-test.py > "$logs/groups" 2>&1 || return 1
    for module in xcresult conversations; do
        printf '%s.py -m doctest -v %q\n' "$module" "$ROOT/scripts/$module.py" >> "$logs/groups"
    done
    LOGS="$logs" xargs -P "$(sysctl -n hw.ncpu)" -L 1 sh -c \
        'log="$LOGS/$1"; shift; python3 -I "$@" > "$log.log" 2>&1 || mv "$log.log" "$log.failed"' sh \
        < "$logs/groups"
}

case "$MODE" in
    fast)
        if [ "${#ONLY[@]}" -gt 0 ]; then
            echo "fast runs the whole package; a test filter is for sim: scripts/test.sh sim ${ONLY[*]}" >&2
            exit 64
        fi
        logs="$RESULTS/scripts"
        rm -rf "$logs"
        mkdir -p "$logs"
        script_tests &
        scripts_pid=$!
        log="$RESULTS/fast.log"
        status=0
        swift test --package-path "$PACKAGE" --disable-xctest --quiet 2>&1 | tee "$log" ||
            status=$?
        xcresult package "$log"
        scripts_status=0
        wait "$scripts_pid" || scripts_status=$?
        [ "$status" -eq 0 ] || failed "$status"
        if [ "$scripts_status" -ne 0 ]; then
            cat "$logs/groups"
            echo "listing or starting the script tests failed" >&2
            failed 1
        fi
        xcresult scripts "$logs"
        if compgen -G "$logs/*.failed" > /dev/null; then
            for failure in "$logs"/*.failed; do
                echo "== ${failure##*/}"
                cat "$failure"
            done
            echo "script tests failed: the logs above, and every group's in $logs" >&2
            failed 1
        fi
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
