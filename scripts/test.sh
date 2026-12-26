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
# and shell scripts each test starts, so each class's tests are dealt into groups of at most four
# that run side by side, a process a core, each forked from one that has loaded every file. A
# group's output is its log, <file>.<class>.<n>.log, or .failed when it fails; when a file can't be
# loaded, or the run stops midway, run.failed says why.
script_tests() {
    local folder=$1
    touch "$folder/started"
    python3 -I -c '
import doctest, importlib.util, os, sys, unittest
folder, split = sys.argv[1], sys.argv.index("--")
# The classes whose tests take longest each go first, so the last groups to start are short.
SLOWEST = ["Tidy", "TidyWorktrees", "TidySlices", "PushReminder", "Shared", "Push", "Arguments", "Reverts"]
def load(path):
    spec = importlib.util.spec_from_file_location("listed", path)
    module = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(module)
    return module
def tests_pass(tests):
    return unittest.TextTestRunner().run(unittest.TestSuite(tests)).wasSuccessful()
def doctests_pass(path):
    return doctest.testmod(load(path), verbose=True).failed == 0
groups = []
for path in sys.argv[2:split]:
    for tests in map(list, unittest.defaultTestLoader.loadTestsFromModule(load(path))):
        count = -(-len(tests) // 4)
        for n in range(count):
            kind = type(tests[0]).__name__
            rank = SLOWEST.index(kind) if kind in SLOWEST else len(SLOWEST)
            groups.append((rank, f"{os.path.basename(path)}.{kind}.{n}", tests_pass, tests[n::count]))
groups.sort(key=lambda group: group[0])
groups += [(None, os.path.basename(path), doctests_pass, path) for path in sys.argv[split + 1:]]
running = {}
def wait_for_one():
    pid, status = os.wait()
    log = running.pop(pid)
    if status:
        os.rename(log + ".log", log + ".failed")
for _, name, passes, tests in groups:
    if len(running) == os.cpu_count():
        wait_for_one()
    log = os.path.join(folder, name)
    pid = os.fork()
    if not pid:
        status = 1
        try:
            os.dup2(os.open(os.devnull, os.O_RDONLY), 0)
            os.dup2(os.open(log + ".log", os.O_WRONLY | os.O_CREAT, 0o644), 1)
            os.dup2(1, 2)
            status = 0 if passes(tests) else 1
            sys.stdout.flush()
        except BaseException:
            sys.excepthook(*sys.exc_info())
        finally:
            sys.stderr.flush()
            os._exit(status)
    running[pid] = log
while running:
    wait_for_one()
' "$folder" "$ROOT"/scripts/*-test.py -- "$ROOT/scripts/xcresult.py" "$ROOT/scripts/conversations.py" \
        "$ROOT/scripts/ci-times.py" 2> "$folder/run.stderr" || mv "$folder/run.stderr" "$folder/run.failed"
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
        script_tests "$scripts"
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
        wait "$scripts_pid" || status=1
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
        done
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
