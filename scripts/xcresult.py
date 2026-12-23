#!/usr/bin/env python3
"""Compact summaries of an .xcresult bundle for humans and agents.

    scripts/xcresult.py build <bundle>   one line per error and warning, 1-based line numbers
    scripts/xcresult.py tests <bundle> [filter...]
                                         one-line totals plus each failure's message; exits 1
                                         when no tests ran, a filter matched none that ran, or
                                         there is no summary
    scripts/xcresult.py failed <bundle>  one line naming the tests that failed, or nothing when
                                         none did or there is no summary; always exits 0
    scripts/xcresult.py times <bundle>   each test bundle's time against its local budget, each
                                         UI test's, and any DesignSystem test over its own;
                                         reports only, and always exits 0
    scripts/xcresult.py package <log>    the package tests' time on macOS, from swift test's
                                         output, against its budget; always exits 0
    scripts/xcresult.py scripts <folder> the scripts' own tests' count and time, from the logs
                                         scripts/test.sh leaves there, against their budget;
                                         always exits 0
    scripts/xcresult.py faults <log>     each SwiftUI fault the app logged and its count, from
                                         `log show --style compact`, or nothing when it logged
                                         none; always exits 0

The budgets are defined here once; scripts/test.sh and scripts/ci-times.py print against them,
and .claude/rules/testing.md's table repeats them. A run over budget is reported, never failed.

xcresulttool reports 0-based line numbers in its JSON; compilers and editors are 1-based, so
this adds one. Everything else is passed through as-is.
"""
import collections
import json
import pathlib
import re
import subprocess
import sys
from datetime import datetime

ROOT = pathlib.Path(__file__).resolve().parent.parent
PR_WORKFLOW = "FE8B3BCC-1973-4533-BB66-4D047A8E3C22"  # docs/xcode-cloud.md, "PR"

# Budgets in seconds on Xcode Cloud. A local run's are these divided by LOCAL_RATIO, the ratio
# of CI to local times measured in 2026-10 with one test at a time on both, or by the target's
# own in LOCAL_RATIOS. The UI tests ran 1.34 times as long on Xcode Cloud as on a Mac (run 539,
# 421.5 s, against 315.0 s locally on the same code, 2026-11-22; #222's relaunch test 93.8 s
# against 69.3 s), so at 1.25 a run within its local budget was over on Xcode Cloud.
LOCAL_RATIO = 1.25
LOCAL_RATIOS = {"PlusPlusUITests": 1.35}
# The UI tests together get this much a test. Their time is spread over checks that each make
# a distinct claim (#254's breakdown of run 539), and the app gained screens after 360 s was
# set for all of them, so the budget follows the tests rather than being raised whenever the
# suite runs over. Each test's own 90 s rises only when a launch configuration is added.
PER_UI_TEST = 50


# The UI test target's files whose tests launch no app, so take milliseconds and earn no share of
# the UI budget: WaitsTests.swift runs Waits.swift's loops over made-up reads.
LAUNCHES_NOTHING = {"WaitsTests.swift"}


def ui_test_count(folder=ROOT / "PlusPlusUITests"):
    """The UI tests, which a run's UI budget is counted from: the XCTest methods in the UI test
    target's sources, but for the files in LAUNCHES_NOTHING.

    >>> import tempfile
    >>> with tempfile.TemporaryDirectory() as d:
    ...     _ = (pathlib.Path(d) / "A.swift").write_text(
    ...         "    func testOne() {}\\n    func testTwo() throws {}\\n    func helper() {}\\n")
    ...     _ = (pathlib.Path(d) / "WaitsTests.swift").write_text(
    ...         "    func testLoop() {}\\n    func testLoopAgain() {}\\n")
    ...     ui_test_count(pathlib.Path(d))
    2
    """
    return sum(
        len(re.findall(r"^\s*func test\w*\(", p.read_text(), re.M))
        for p in folder.glob("*.swift")
        if p.name not in LAUNCHES_NOTHING
    )


# Per test target: (all its tests, any one of them or None, whether every test is listed).
TARGETS = {
    "WorkoutStoreTests": (10, None, False),
    "SessionTests": (5, None, False),
    "DesignSystemTests": (30, 2, False),
    "PlusPlusUITests": (PER_UI_TEST * ui_test_count(), 90, True),
}
# Targets whose tests, over their own budget on Xcode Cloud, are judged by their local time.
READ_LOCALLY = {"DesignSystemTests"}
PACKAGE = 10  # scripts/test.sh on macOS, both swift test runs' test time, locally
# scripts/test.sh's script tests, from their start to the last group's end, locally, side by side
# with the package's: 10.5 s on 2026-12-15, under a whole run's 15 s.
SCRIPTS = 13
# A run's start-to-finish time has no budget: in runs 317 and 318 about 250 s of it was Xcode
# Cloud's own steps (machine start, clone, the hand-off to the simulator, collecting results),
# and the last of those varied by 34 s between the two with nothing changed. The tests are
# what this repo controls, so their budgets above are the check.


def when(stamp):
    """Xcode Cloud's timestamp, whose fraction of a second can have any number of digits, or none.

    Python 3.9's fromisoformat takes only 3 or 6, so the fraction is padded or cut to 6 first.
    Shared with scripts/ci-times.py and scripts/nightly-tooling.py. Run with
    `python3 -m doctest scripts/xcresult.py`.

    >>> for s in ["2026-10-27T11:23:44Z", "2026-10-27T11:23:44.4+00:00", "2026-10-27T11:23:44.42Z",
    ...           "2026-10-27T11:23:44.421Z", "2026-10-27T11:23:44.421337-07:00"]:
    ...     print(when(s).isoformat())
    2026-10-27T11:23:44+00:00
    2026-10-27T11:23:44.400000+00:00
    2026-10-27T11:23:44.420000+00:00
    2026-10-27T11:23:44.421000+00:00
    2026-10-27T11:23:44.421337-07:00
    """
    stamp = re.sub(r"\.(\d+)", lambda m: "." + m[1][:6].ljust(6, "0"), stamp)
    return datetime.fromisoformat(stamp.replace("Z", "+00:00"))


def local_ratio(target):
    return LOCAL_RATIOS.get(target, LOCAL_RATIO)


def over(seconds, budget, overage=None):
    mark = overage or " OVER BUDGET"
    return f"{seconds:.1f} s (budget {budget:.3g} s){mark if seconds > budget else ''}"


def parallel_targets(plan_text):
    """The test plan's Swift Testing targets whose tests run at the same time: those the plan
    doesn't mark parallelizable false, since Swift Testing runs its tests in parallel when the
    plan doesn't say. The UI target runs one test at a time (.claude/rules/testing.md)."""
    parallel = set()
    for t in json.loads(plan_text)["testTargets"]:
        name = t["target"]["name"]
        if t.get("parallelizable") is not False and not is_ui(name):
            parallel.add(name)
    return parallel


def is_ui(target):
    return target.endswith("UITests")


def bundle_times(tests, parallel):
    """Each target's time from (target, test, seconds) rows. A serial target's tests add up. A
    parallel target's tests start together and each is timed from that start, so its time is
    its longest test's."""
    times = {}
    for target, _, seconds in tests:
        if target in parallel:
            times[target] = max(times.get(target, 0), seconds)
        else:
            times[target] = times.get(target, 0) + seconds
    return times


def overage(target, per_test, on_ci):
    """What a test over its own budget reads in place of OVER BUDGET, or None. On Xcode Cloud a
    READ_LOCALLY target's test can read over for the machine, not itself, so its line says what
    decides (.claude/rules/testing.md, Budgets)."""
    if on_ci and target in READ_LOCALLY:
        return (", over on Xcode Cloud: slow if it logs fopen, or reads over "
                f"{per_test / local_ratio(target):.3g} s in the whole target locally (.claude/rules/testing.md)")
    return None


def budget_lines(tests, parallel, on_ci):
    """Lines for each target, and for each of its tests that is listed or over its own budget.
    Only a serial target's tests are timed on their own.

    >>> rows = [("DesignSystemTests", "A/slow()", 3.5), ("DesignSystemTests", "A/fast()", 0.1)]
    >>> for line in budget_lines(rows, set(), on_ci=True):
    ...     print(line)
    DesignSystemTests 3.6 s (budget 30 s)
      A/slow() 3.5 s (budget 2 s), over on Xcode Cloud: slow if it logs fopen, or reads over 1.6 s in the whole target locally (.claude/rules/testing.md)
    >>> for line in budget_lines(rows, set(), on_ci=False):
    ...     print(line)
    DesignSystemTests 3.6 s (budget 24 s)
      A/slow() 3.5 s (budget 1.6 s) OVER BUDGET

    The UI tests' local budgets follow their own ratio: #222's 69.3 s relaunch test, 93.8 s on
    Xcode Cloud, reads over. Their budget together is PER_UI_TEST for each UI test there is.

    >>> print(budget_lines([("PlusPlusUITests", "A/relaunch()", 69.3)], set(), on_ci=False)[1])
      A/relaunch() 69.3 s (budget 66.7 s) OVER BUDGET
    >>> TARGETS["PlusPlusUITests"][0] == PER_UI_TEST * ui_test_count()
    True
    """
    lines = []
    by_target = bundle_times(tests, parallel)
    order = list(TARGETS)
    for target in sorted(by_target, key=lambda t: order.index(t) if t in order else len(order)):
        total, per_test, lists_all = TARGETS.get(target, (None, None, False))
        scale = 1 if on_ci else 1 / local_ratio(target)
        seconds = by_target[target]
        lines.append(f"{target} {over(seconds, total * scale) if total else f'{seconds:.1f} s'}")
        if not per_test or target in parallel:
            continue
        for t, name, s in sorted(tests, key=lambda row: -row[2]):
            if t == target and (lists_all or s > per_test * scale):
                lines.append(f"  {name} {over(s, per_test * scale, overage(target, per_test, on_ci))}")
    return lines


def load(*subcommand, bundle):
    args = ["xcrun", "xcresulttool", "get", *subcommand, "--path", bundle, "--compact"]
    try:
        return json.loads(subprocess.run(args, capture_output=True, text=True, check=True).stdout)
    except (subprocess.CalledProcessError, json.JSONDecodeError):
        return None


def location(issue):
    url = issue.get("sourceURL") or ""
    if not url:
        return ""
    path = url.split("file://")[-1].split("#")[0]
    if "StartingLineNumber=" not in url:
        return path
    line = int(url.split("StartingLineNumber=")[1].split("&")[0]) + 1
    return f"{path}:{line}"


def build(bundle):
    data = load("build-results", bundle=bundle) or {}
    for kind in ("errors", "warnings"):
        for issue in data.get(kind) or []:
            print(f"{kind[:-1]}: {location(issue)}: {issue.get('message', '')}")


def unmatched(filters, ran):
    """The -only-testing filters that name none of the tests that ran, each "<target>/<test
    identifier>". A filter names a target, a suite in it, or a test, with or without its "()".

    >>> ran = ["SessionTests/LogTests/logs()", "PlusPlusUITests/RenameUITests/testRename()"]
    >>> unmatched(["SessionTests", "PlusPlusUITests/RenameUITests/testRename"], ran)
    []
    >>> unmatched(["SessionTests/LogTests", "PlusPlusUITests/RenameUITest", "Session"], ran)
    ['PlusPlusUITests/RenameUITest', 'Session']
    """
    return [f for f in filters
            if not any(t == f or t.startswith((f + "/", f + "(")) for t in ran)]


def test_identifiers(bundle):
    """(target, identifier, node) for each test case in the bundle, or None with no results."""
    data = load("test-results", "tests", bundle=bundle)
    if not data:
        return None
    rows = []

    def walk(node, target=None):
        if node.get("nodeType") in ("Unit test bundle", "UI test bundle"):
            target = node.get("name")
        if node.get("nodeType") == "Test Case":
            rows.append((target, node.get("nodeIdentifier"), node))
            return
        for child in node.get("children") or []:
            walk(child, target)

    for node in data.get("testNodes") or []:
        walk(node)
    return rows


def tests(bundle, *filters):
    s = load("test-results", "summary", bundle=bundle)
    if not s:
        print(f"no test summary in {bundle}")
        return 1
    print(
        f"tests: {s.get('result')} total={s.get('totalTestCount')} "
        f"passed={s.get('passedTests')} failed={s.get('failedTests')} skipped={s.get('skippedTests')}"
    )
    for failure in s.get("testFailures") or []:
        print(f"  FAIL {failure.get('testName')}: {(failure.get('failureText') or '').strip()}")
    # xcodebuild reports success for an -only-testing identifier that matches nothing.
    if not s.get("totalTestCount"):
        print("no tests ran; an -only-testing identifier that matches nothing does this: name the "
              "target first, as in PlusPlusUITests/RenameUITests")
        return 1
    # Beside a filter that matches, one that matches nothing runs nothing and fails nothing.
    if filters:
        ran = [f"{target}/{identifier}" for target, identifier, _ in test_identifiers(bundle) or []]
        missed = unmatched(filters, ran)
        for f in missed:
            print(f"no test that ran matches {f}: check its spelling, and name the target first")
        if missed:
            return 1
    return 0


def failed_line(identifiers, count=0):
    """Which tests failed, on one line, each named once and the first four by name. `count` is
    the summary's own, for a bundle that lists fewer failures than it counts.

    >>> failed_line(["A/one()", "A/one()", "B/two()"])
    '2 tests failed: A/one(), B/two()'
    >>> failed_line(["A/one()"])
    '1 test failed: A/one()'
    >>> failed_line(["A/1()", "A/2()", "A/3()", "A/4()", "A/5()", "A/6()"])
    '6 tests failed: A/1(), A/2(), A/3(), A/4(), and 2 more'
    >>> failed_line(["A/one()"], count=3)
    '3 tests failed: A/one(), and 2 more'
    >>> failed_line([])
    ''
    """
    names = list(dict.fromkeys(identifiers))
    total = max(len(names), count)
    if not names:
        return ""
    shown = names[:4]
    more = [f"and {total - len(shown)} more"] if total > len(shown) else []
    return f"{total} test{'' if total == 1 else 's'} failed: {', '.join(shown + more)}"


def failed(bundle):
    """The verdict line's names (scripts/test.sh): read through `tail`, a failed run's times list
    every test that ran, and two runs that fail for different tests look the same."""
    s = load("test-results", "summary", bundle=bundle) or {}
    line = failed_line(
        [f.get("testIdentifierString") or f.get("testName") or "?" for f in s.get("testFailures") or []],
        s.get("failedTests") or 0,
    )
    if line:
        print(line)
    return 0


def case_seconds(node, parallel):
    # A parameterized test's own duration is the mean of its cases. Run one at a time, its cost
    # is their sum; in parallel, its longest case's.
    cases = [c.get("durationInSeconds") or 0 for c in node.get("children") or []
             if c.get("nodeType") == "Arguments"]
    if cases:
        return max(cases) if parallel else sum(cases)
    return node.get("durationInSeconds") or 0


def package(log):
    # Each swift test run ends "Test run with N tests in M suites passed after X seconds."
    text = pathlib.Path(log).read_text(errors="replace")
    runs = re.findall(r"Test run with \d+ tests? .*? after ([\d.]+) seconds", text)
    if not runs:
        print("package tests: no test run's time in swift test's output")
    else:
        print(f"package tests {over(sum(map(float, runs)), PACKAGE)}")
    return 0


def script_test_count(text):
    """The tests a group's log says ran: unittest's "Ran N tests", or doctest -v's "N tests in M
    items." (every Python's, where the line after it changed in 3.13).

    >>> script_test_count("...\\nRan 6 tests in 1.2s\\n\\nOK\\n")
    6
    >>> script_test_count("3 items passed all tests:\\n8 tests in 4 items.\\n7 passed and 1 failed.\\n")
    8
    """
    found = re.findall(r"^(?:Ran (\d+) tests? in |(\d+) tests? in \d+ items?\.)", text, re.M)
    return sum(int(ran or doctests) for ran, doctests in found)


def scripts(folder):
    # scripts/test.sh touches "started" first; each group's log is written as it ends.
    folder = pathlib.Path(folder)
    logs = [p for p in folder.glob("*") if p.suffix in (".log", ".failed")]
    if not logs or not (folder / "started").exists():
        print(f"script tests: no group's log in {folder}")
        return 0
    count = sum(script_test_count(p.read_text(errors="replace")) for p in logs)
    seconds = max(p.stat().st_mtime for p in logs) - (folder / "started").stat().st_mtime
    print(f"script tests {count} in {over(seconds, SCRIPTS)}")
    return 0


# Faults the system logs whatever the app does, each with where that was shown. One the app may
# cause stays out, however often it comes: the line is how it gets noticed.
SYSTEM_FAULTS = {
    # #259: a view with no app code, a GlassEffectContainer whose interactive glass morphs into
    # plain glass, logs it, as Add exercise's search field does on opening.
    "glassEffect() tried to update multiple times per frame.",
    # #259: a plain Button that repeats while held logs it on its first quick tap.
    "onChange(of: ButtonInteractionPhase) action tried to update multiple times per frame.",
}


def fault_lines(text):
    """A line for each SwiftUI fault in the log, most frequent first, less the system's own. The
    lines below are the app's, from runs in 2026-11 and 2026-12.

    >>> log = '''Timestamp               Ty Process[PID:TID]
    ... 2026-12-04 00:32:40.449 F  PlusPlus[91468:647351a] [com.apple.SwiftUI:Invalid Configuration] Geometry action is cycling between duplicate values.
    ... 2026-12-16 00:22:37.879 E  PlusPlus[32265:bf6acb] [com.apple.app_launch_measurement:General] Failed to send CA Event
    ... 2026-12-16 00:22:49.441 F  PlusPlus[32265:bf6aa4] [com.apple.SwiftUI:Invalid Configuration] Cannot set selected sheet detent if it is not included
    ... 2026-12-16 00:22:56.803 F  PlusPlus[32302:bf6de5] [com.apple.SwiftUI:Invalid Configuration] <OnScrollGeometryChange Modifier> tried to update multiple times per frame.
    ... 2026-12-16 00:22:56.804 F  PlusPlus[32302:bf6de5] [com.apple.SwiftUI:Invalid Configuration] <OnScrollGeometryChange Modifier> tried to update multiple times per frame.
    ... 2026-12-16 00:23:32.851 F  PlusPlus[32335:bf70c7] [com.apple.SwiftUI:Invalid Configuration] glassEffect() tried to update multiple times per frame.
    ... 2026-12-16 00:24:15.614 F  PlusPlus[32433:bf7577] [com.apple.UIKit:UIScreen] Invalid UIScreen coordinate space conversion
    ... 2026-12-16 00:24:17.546 F  PlusPlus[32433:bf765f] (libsystem_trace.dylib) QUARANTINED DUE TO HIGH LOGGING VOLUME
    ... 2026-12-16 00:24:34.420 F  PlusPlus[32433:bf7577] [com.apple.SwiftUI:Invalid Configuration] onChange(of: ButtonInteractionPhase) action tried to update multiple times per frame.
    ... '''
    >>> for line in fault_lines(log):
    ...     print(line)
    2 x <OnScrollGeometryChange Modifier> tried to update multiple times per frame.
    1 x Geometry action is cycling between duplicate values.
    1 x Cannot set selected sheet detent if it is not included
    >>> fault_lines("Timestamp               Ty Process[PID:TID]\\n")
    []
    """
    messages = re.findall(r"^\S+ \S+ F +\S+ \[com\.apple\.SwiftUI:[^\]]*\] (.*\S)", text, re.M)
    counts = collections.Counter(m for m in messages if m not in SYSTEM_FAULTS)
    return [f"{count} x {message}" for message, count in counts.most_common()]


def faults(log):
    lines = fault_lines(pathlib.Path(log).read_text(errors="replace"))
    if lines:
        print("SwiftUI faults the app logged (reported, never failed):")
        for line in lines:
            print(f"  {line}")
    return 0


def times(bundle):
    cases = test_identifiers(bundle)
    if cases is None:
        print(f"no test results in {bundle}")
        return 0
    parallel = parallel_targets((ROOT / "PlusPlus.xctestplan").read_text())
    rows = [(target, identifier, case_seconds(node, target in parallel)) for target, identifier, node in cases]
    print("times against local budgets (reported, never failed):")
    for line in budget_lines(rows, parallel, on_ci=False):
        print(f"  {line}")
    return 0


if __name__ == "__main__":
    commands = {"build": build, "tests": tests, "failed": failed, "times": times, "package": package, "scripts": scripts, "faults": faults}
    if len(sys.argv) < 3 or sys.argv[1] not in commands or (len(sys.argv) > 3 and sys.argv[1] != "tests"):
        print(__doc__, file=sys.stderr)
        sys.exit(64)
    sys.exit(commands[sys.argv[1]](*sys.argv[2:]))
