#!/bin/bash
# Runs tests.
#
#   scripts/test.sh          # fast: the package on macOS, no simulator, beside the scripts' own
#                            # tests. Seconds.
#   scripts/test.sh scripts  # the scripts' own tests alone, as "PR check" runs them
#   scripts/test.sh sim      # the app scheme on the simulator: package, snapshot, and UI tests;
#                            # on a shared simulator after scripts/sim.sh reset
#   scripts/test.sh sim WorkoutStoreTests/WorkoutStoreContainerTests   # -only-testing filter
#   scripts/test.sh sim PlusPlusUITests/LiveWorkoutUITests PlusPlusUITests/RowDragUITests  # several
#   scripts/test.sh sim largest-text   # the UI tests that audit the app at the largest text size,
#                            # for any change to a screen; goes beside other filters too
#
# The package declares a macOS platform so its tests run with `swift test` and no simulator.
# Tests that need UIKit are compiled out there and run in the simulator tier, whose test
# plan includes the package test targets, so `sim` covers the package tests `fast` runs.
#
# Each run prints its times against the budgets in scripts/xcresult.py, and never fails on them.
# A simulator run then prints the SwiftUI faults the app logged during it, if any.
source "$(dirname "${BASH_SOURCE[0]}")/common.sh"

MODE="${1:-fast}"
ONLY=("${@:2}")
# What `sim largest-text` runs: the UI test classes that run the accessibility audit or launch at
# the largest text size. scripts/run-test.py fails when one is missing.
LARGEST_TEXT=(PlusPlusUITests/TitleWrappingUITests)

# The last line says how the run went, as "tests ok" does: piped into `tail`, a run's exit status
# is `tail`'s, and the times printed after a failure would otherwise be the last thing read. A
# simulator run's line names the tests that failed (`xcresult failed`): the times list every test
# that ran, so two runs that fail for different tests read alike from their last lines.
failed() {
    echo "tests FAILED ($MODE), exit $1: ${2:+$2; }see above"
    exit "$1"
}

# The scripts' own tests, every scripts/*-test.py and the doctests of xcresult.py,
# conversations.py, and ci-times.py, into the folder given. They need no simulator or network, and
# "PR check" runs them on every PR. One after another they took over a minute, most of it the git
# and shell scripts each test starts, so each file's tests are dealt into groups of about six that
# run side by side, a process a core. A group's output is its log, <name>.log, or <name>.failed when
# it fails; a listing that fails leaves listing.failed. Fails only when xargs cannot run.
script_tests() {
    local folder=$1
    touch "$folder/started"
    # A line a group: its log's name, then python3's arguments. The biggest files go first, so
    # the last groups to start are short.
    python3 -I -c '
import importlib.util, shlex, sys, unittest
def ids(tests):
    for test in tests:
        yield from ids(test) if isinstance(test, unittest.TestSuite) else [test.id().split(".", 1)[1]]
split = sys.argv.index("--")
files = []
for path in sys.argv[1:split]:
    spec = importlib.util.spec_from_file_location("listed", path)
    module = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(module)
    files.append((path, list(ids(unittest.defaultTestLoader.loadTestsFromModule(module)))))
for path, names in sorted(files, key=lambda f: -len(f[1])):
    name, groups = path.rsplit("/", 1)[-1], -(-len(names) // 6)
    for group in range(groups):
        print(shlex.quote(f"{name}.{group}"), shlex.quote(path), *names[group::groups])
for path in sys.argv[split + 1:]:
    print(shlex.quote(path.rsplit("/", 1)[-1]), "-m doctest -v", shlex.quote(path))
' "$ROOT"/scripts/*-test.py -- "$ROOT/scripts/xcresult.py" "$ROOT/scripts/conversations.py" \
        "$ROOT/scripts/ci-times.py" \
        > "$folder/groups" 2> "$folder/listing.stderr" || {
        mv "$folder/listing.stderr" "$folder/listing.failed"
        return 0
    }
    LOGS="$folder" xargs -P "$(getconf _NPROCESSORS_ONLN)" -L 1 sh -c \
        'out="$LOGS/$1"; shift; python3 -I "$@" > "$out.log" 2>&1 || mv "$out.log" "$out.failed"' sh \
        < "$folder/groups"
}

# Prints the count and time of the tests script_tests left in the folder given, and each failed
# group's log. Fails when a group did.
report_script_tests() {
    local folder=$1 failure
    xcresult scripts "$folder"
    compgen -G "$folder/*.failed" > /dev/null || return 0
    for failure in "$folder"/*.failed; do
        echo "== ${failure##*/}"
        cat "$failure"
    done
    echo "script tests failed: the logs above, and every group's in $folder" >&2
    return 1
}

# Prints the SwiftUI faults the app logged since the time given, in seconds since 1970: nothing
# else reads its log during a run, and no test can.
report_faults() {
    local log="$RESULTS/faults.log"
    if xcrun simctl spawn "$SIMULATOR_UDID" log show --start "@$1" --style compact --predicate \
        "process == \"$SCHEME\" AND subsystem == \"com.apple.SwiftUI\" AND messageType == fault" \
        > "$log" 2>&1; then
        xcresult faults "$log"
    else
        echo "could not read the app's log for SwiftUI faults: see $log"
    fi
}

case "$MODE" in
    scripts)
        scripts="$RESULTS/scripts"
        rm -rf "$scripts"
        mkdir -p "$scripts"
        script_tests "$scripts" || { echo "xargs could not run the script tests" >&2; failed 1; }
        report_script_tests "$scripts" || failed 1
        ;;
    fast)
        if [ "${#ONLY[@]}" -gt 0 ]; then
            echo "fast runs the whole package; a test filter is for sim: scripts/test.sh sim ${ONLY[*]}" >&2
            exit 64
        fi
        # The package's build and the scripts' tests each use every core, so one slot holds both.
        [ -n "${PLUSPLUS_NO_BUILD_SLOT:-}" ] || { build_slot "$ROOT/scripts/test.sh" fast; exit; }
        scripts="$RESULTS/scripts"
        rm -rf "$scripts"
        mkdir -p "$scripts"
        script_tests "$scripts" &
        scripts_pid=$!
        log="$RESULTS/fast.log"
        status=0
        swift test --package-path "$PACKAGE" --disable-xctest --quiet 2>&1 | tee "$log" ||
            status=$?
        # `--quiet` drops the compiler's messages, so a package that doesn't compile fails with
        # "error: Build failed" alone. Built again, which compiles only what failed, for them.
        if grep -q '^error: Build failed' "$log"; then
            swift build --package-path "$PACKAGE" --build-tests 2>&1 |
                sed -n $'s/\x1b\\[[0-9;]*m//g; /: error: /p' | sort -u | tee -a "$log" || true
        fi
        xcresult package "$log"
        wait "$scripts_pid" || { echo "xargs could not run the script tests" >&2; status=1; }
        report_script_tests "$scripts" || [ "$status" -ne 0 ] || status=1
        [ "$status" -eq 0 ] || failed "$status"
        ;;
    sim)
        # zsh leaves an unquoted $VAR whole, so a list of filters can arrive as one argument
        # with spaces, which matches no test.
        for identifier in ${ONLY[@]+"${ONLY[@]}"}; do
            if [[ "$identifier" =~ [[:space:]] ]]; then
                echo "\"$identifier\" has a space: pass each filter as its own argument (zsh doesn't split an unquoted \$VAR; use \${=VAR} or an array)" >&2
                exit 64
            fi
            # Passed on as it is, it names no test, and the run says so only after its build.
            if [[ "$identifier" == -* ]]; then
                echo "\"$identifier\" is a flag: pass the identifier alone, as in PlusPlusUITests/RenameUITests" >&2
                exit 64
            fi
        done
        filters=()
        for identifier in ${ONLY[@]+"${ONLY[@]}"}; do
            if [ "$identifier" = largest-text ]; then
                filters+=("${LARGEST_TEXT[@]}")
            else
                filters+=("$identifier")
            fi
        done
        ONLY=(${filters[@]+"${filters[@]}"})
        only=()
        for identifier in ${ONLY[@]+"${ONLY[@]}"}; do
            only+=(-only-testing:"$identifier")
        done
        # Built first, for a simulator only named, so a wait for a build slot holds no simulator
        # and a long test run holds no build slot. The last run's results go first, so a failed
        # build can't leave them to be read as this run's.
        rm -rf "$RESULTS/test.xcresult"
        SIMULATOR_NAME="${SIMULATOR_NAME:-$(shared_simulators any)}" \
            run_xcodebuild test-build build-for-testing ${only[@]+"${only[@]}"} ||
            failed $? "no test ran"
        # Whatever the last session left on the simulator (dark mode, a minimized keyboard) is
        # what the UI tests would see. Only a shared simulator is reset, which borrows it: the reset
        # can reboot, and any other simulator is a person's.
        if is_shared_simulator; then
            "$ROOT/scripts/sim.sh" reset
            held_simulator
            # A workout left running keeps its Live Activity through a reboot, and liveactivitiesd
            # launches the app for it, suspended, seconds after boot; XCUITest's first launch
            # then ends that process and can fail on it ("No such process"). Uninstalling ends
            # the process and its activities; the test run installs the app afresh.
            if bundle_id=$(app_bundle_id 2> /dev/null); then
                xcrun simctl uninstall "$SIMULATOR_UDID" "$bundle_id"
            fi
        else
            held_simulator
            echo "not resetting \"$SIMULATOR_NAME\": only a shared simulator is reset" >&2
        fi
        status=0
        started=$(date +%s)
        PLUSPLUS_NO_BUILD_SLOT=1 run_xcodebuild test test-without-building ${only[@]+"${only[@]}"} || status=$?
        # The summary also fails a run that executed no tests, or none a filter names;
        # xcodebuild's own failure wins.
        if ! xcresult tests "$RESULTS/test.xcresult" ${ONLY[@]+"${ONLY[@]}"} && [ "$status" -eq 0 ]; then
            status=1
        fi
        xcresult times "$RESULTS/test.xcresult"
        report_faults "$started"
        [ "$status" -eq 0 ] || failed "$status" "$(xcresult failed "$RESULTS/test.xcresult")"
        ;;
    *)
        echo "usage: scripts/test.sh [fast|scripts|sim] [only-testing-identifier...]" >&2
        exit 64
        ;;
esac
echo "tests ok ($MODE)"
