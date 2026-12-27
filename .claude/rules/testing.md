---
paths: ["Packages/Tests/**", "PlusPlusUITests/**"]
---

# Testing

Every test runs in the check that blocks a merge. A test that isn't worth blocking a merge is
not worth keeping, so no tier or suite runs as a report only; speed comes from cutting and
fixing tests, never from moving them out of the check.

Swift Testing (`@Test`, `#expect`, `#require`) for everything except UI automation and
performance, which stay on XCTest by Apple's own guidance.

Put a test in the cheapest tier that can hold it, and judge every test, new or old, by the
rubric below.

## The rubric

A test earns its place when it passes A to F; a UI check also names what only the running app
shows (G), and is weighed by H and I, since it costs the most.

- **A. Unique**: it fails for a break no other test catches. One that duplicates a lower test
  goes. ([Fowler](https://martinfowler.com/articles/practical-test-pyramid.html); Khorikov,
  *Unit Testing Principles, Practices, and Patterns*, ch. 4)
- **B. Cheapest tier**: as low as it can sit and still catch that break.
  ([Fowler](https://martinfowler.com/bliki/TestPyramid.html);
  [Software Engineering at Google, ch. 11](https://abseil.io/resources/swe-book/html/ch11.html);
  [Apple](https://developer.apple.com/documentation/xcode/adding-tests-to-your-xcode-project))
- **C. Fast**: seconds only where real time is what's tested; state set by launch argument,
  not by steps. ([Beck](https://testdesiderata.com/);
  [WWDC20 10091](https://developer.apple.com/videos/play/wwdc2020/10091/))
- **D. Deterministic**: same code, same result, in any order; no sleeps, no retries.
  ([Fowler](https://martinfowler.com/articles/nonDeterminism.html);
  [WWDC22 110361](https://developer.apple.com/videos/play/wwdc2022/110361/))
- **E. Behavioral**: it fails when behavior changes, not when code moves. A test that restates a
  tuned value (a duration, a curve, a spring) fails on every retune and passes the bug it was
  written for: test what the value does (a travel only goes forward, never past the node), or
  nothing.
  ([Beck](https://testdesiderata.com/); [Google Testing Blog](https://testing.googleblog.com/2013/08/testing-on-toilet-test-behavior-not.html))
- **F. Specific**: its name says the guarantee, and a failure names its cause.
  ([WWDC20 10091](https://developer.apple.com/videos/play/wwdc2020/10091/);
  [Dodds](https://kentcdodds.com/blog/effective-snapshot-testing))
- **G. Predictive**: what passes would hold on the device. The only reason to pay for a UI
  test. ([Dodds](https://kentcdodds.com/blog/the-testing-trophy-and-testing-classifications))
- **H. Likely to come back**: the break is likely to return, because the code it guards is
  still changing, or the code it runs through is shared and changes for other features. High:
  among the most-changed files on `main` lately, or a queued card changes the code around it.
  Low: a one-off bug fixed at its cause and pinned by a cheaper test, or one that never reached
  `main`. A check whose feature a queued card replaces dies with it.
  ([Google Testing Blog](https://testing.googleblog.com/2020/08/code-coverage-best-practices.html):
  testing should be "a function of … how often you will need to touch/change the code";
  [Marick, *When Should a Test Be Automated?*](http://www.exampler.com/testing-com/writings/automate.pdf):
  "Automated tests produce their value after the code changes"; Beck, "How deep are your unit
  tests?": "If I don't typically make a kind of mistake … I don't test for it"; Bach,
  *Heuristic Risk-Based Testing*; Nagappan and Ball, *Use of Relative Code Churn Measures to
  Predict System Defect Density*)
- **I. Noticed in use**: the maintainer would see the break by using the app within a day, on
  a path he uses daily, and it costs only a redo. He uses it in dark, at the default text size,
  without VoiceOver, and tries every slice before it merges; nothing at AX5, nothing VoiceOver
  reads, and nothing that loses work is noticed in use.
  ([Software Engineering at Google, ch. 14](https://abseil.io/resources/swe-book/html/ch14.html):
  dogfooding finds "unanticipated behaviors", but "manual regression testing does not scale
  sublinearly"; Marick's cost of a check by hand, and John Daly's "What bugs aren't I finding
  while I'm doing that?"; `docs/principles.md`, "Reliability before novelty")

A UI check that isn't noticed in use stays, unless another test holds it (A). One that is
noticed in use stays only if it is likely to come back and a break would block other work or
lose data, or if it costs under about 2 s.

## Where each guarantee goes

Cheapest first. The tests' display names are the inventory of what each tier holds.

| Guarantee | Tier |
|---|---|
| A rule or arithmetic: the store, the launch rule, names, plans, moves, supersets, a drag's, drawer's, or pairing's math, a workout's time, where a workout is and what a log leads to | Package (`WorkoutStoreTests`, `DesignSystemTests` logic): macOS and the simulator, milliseconds |
| What a saved store reopens as, and a schema upgrade on disk | Package, over an in-memory container (a second store on it is a relaunch) or a file |
| The order the session sends its writes in, and what it names a workout | Package (`SessionTests`), over an in-memory container, waiting on `writesLanded()` |
| How a component looks at a moment, in dark: at rest, editing, mid-drag, at AX5 | Snapshot, through `assertThemedSnapshots` |
| What layout does over time: a live text size change, every layout pass, focus, the frame clock | Hosted view, in a `UIWindow.sceneless` |
| What a script in `scripts/` decides: the night's gates, parsing CI's output | Its `unittest` file or doctest, run by `scripts/test.sh` and CI |
| That the app logs no SwiftUI fault | No test: `scripts/test.sh sim` prints each logged during its own run (not Xcode Cloud's), with its count, failing on none |
| What only the running app shows: the real keyboard and text system, gesture arbitration with the scroll view, system chrome composed in the app (sheets, search, swipe actions, bars, dialogs), VoiceOver frames, the accessibility audit at AX5, and what a relaunch brings back | UI test |

- **A UI check proves the wire, once per gesture.** Where a gesture's variants differ only in
  arithmetic the package holds (where a row lands, which neighbor pairs, a span's ends), one
  UI check shows the gesture reaches that arithmetic, and the package holds the variants.
- **One relaunch checks every saved field at once**; the package holds each field's round
  trip. A relaunch costs 5 to 7 s on CI.
- **Rows come from `-seedExercises`**, not adds through the picker, unless the add is what's
  checked.
- **A UI test screenshots only once it has failed** (`attach(named:)`).
- **Hosted and snapshot tests are main-actor work**, and `DesignSystemTests` runs them one at
  a time (the test plan's `parallelizable: false`), so each one's own time is read, and a slow
  one is named.

## Budgets

Reported, never failed on: `scripts/test.sh` prints the package's and the scripts', `scripts/test.sh sim` each
target's and each UI test's, and `scripts/ci-times.py <branch>` an Xcode Cloud run's. Defined
in `scripts/xcresult.py`. Local is CI divided by 1.25, or 1.35 for UI tests, measured one test
at a time. The UI tests together get 50 s a test: their time is spread over checks each making
a distinct claim. A test's 90 s rises only with a new launch configuration.

| Tier | Xcode Cloud | Local |
|---|---|---|
| Package on macOS, both runs' test time | | 10 s |
| Script tests, beside the package's | | 13 s |
| `WorkoutStoreTests` | 10 s | 8 s |
| `SessionTests` | 5 s | 4 s |
| `DesignSystemTests` | 30 s | 24 s |
| a `DesignSystemTests` test | 2 s | 1.6 s |
| each UI test | 90 s | 66.7 s |

A target's budget holds its wall time: a serial target's tests' sum, a parallel Swift Testing
target's longest test.

A test over its budget is fixed at its cause (setup through the UI, a fixed wait, a launch, a
held main actor), or named with its time in the report that adds it. A run's first test
carries the process's warm-up, so it can read over on its own (up to about 2.3 s for
`DesignSystemTests`' first on Xcode Cloud).

A snapshot whose reference matches only within the perceptual tolerance is compared through
CoreImage, and the first such comparison in a run sets it up: 0.4 s locally, up to about 6 s on
Xcode Cloud, which renders on the same runtime byte for byte as a Mac does. The test that pays
it logs `fopen failed for data file` twice; re-record its reference.

In 2026-11, other `DesignSystemTests` tests read up to about 8 s on Xcode Cloud, a different few
each run, with no cause found. So such a test, with no `fopen` line, is slow only if it is also
over 1.6 s in `scripts/test.sh sim DesignSystemTests` (the whole target: a filter to the one test
would read its warm-up), and `scripts/ci-times.py` marks it so rather than over budget.

## Snapshots and hosted views

A snapshot draws `EditableTitleContent` from plain values, reached with `@testable import`:
`blinks: false` holds the `_` lit, a nil focus binding leaves it unfocused, and a forced
`selection` (an `NSRange`) puts the caret. A snapshot cannot show a caret the text system
placed, nor a height kept from the text size before, which is why those are hosted views. A
moment of motion is drawn through an internal initializer, as a held row is through `Rail`'s
and the drawer through `SideDrawer`'s `progress:`; a suggestion's arrival comes from
`typingFrame(of:at:)`'s values.

Read an image's pixels through `Coverage`, Accelerate, or `memcmp`: in a Debug build, a closure
for each byte takes longer than drawing the image.

A failed snapshot's images are attachments in the result bundle: `xcrun xcresulttool export
attachments --path .build/results/test.xcresult --output-path <folder>`.

## UI tests

There is one UI test per launch configuration, split by feature where one test would pass the
UI test budget, each a series of named `XCTContext.runActivity` checks:
`RenameUITests/testRenameAtDefaultSize`, `RowDragUITests/testDragAndDeleteRows`,
`TitleWrappingUITests/testWrappedTitleAtLargestTextSize` and
`testWorkoutAndFiltersAtLargestTextSize`,
`WorkoutAutosaveUITests/testWorkoutSurvivesRelaunch`,
`WorkoutDrawerUITests/testDrawerSwitchesWorkouts` (a workout seeded),
`RowSwipeUITests/testRowSwipedOpenClosesAsItBecomesCurrent`,
`LiveWorkoutUITests/testLiveWorkoutSurvivesRelaunch`,
`WorkoutFinishUITests/testFinishKeyKeepsTheWorkout` (one exercise of one set seeded),
`RestAfterAddUITests/testRowsStayThroughARestAfterAnAdd`, and
`ReduceMotionUITests/testStartAndAMoveLandUnderTheBar`. A new check joins the test for its launch only
when it names what only the running app shows (G) and the lower test that holds the rest, sets
its state up by launch argument, and keeps its test within the UI budget; otherwise it goes in
a cheaper tier. Every test launches with `-resetStore YES`, so it starts from a new workout and
not the one the last test saved, and with `-noUIKitAnimations YES`; the relaunch tests add
`-fallbackNames YES`, muscle-group names, which a test can predict where the standard names
follow the workout's fresh id; and `-seedExercises <id,id,…>` with `-seedName <name>` starts
from a workout of those built-in exercises, `-seedSets <n>` giving each that many sets and
`-seedWorkout <n>` starting it with its first `n` sets logged (all `LaunchOptions`,
Debug only). A test that needs both a seeded workout and a new one launches into the seeded
one and pushes the new one from Workouts (`openNewWorkout()`), not a second launch.
With UIKit's animations off, the keyboard and sheets appear at once, and XCTest's wait for
animations can't stall (`LaunchOptions.turnsOffUIKitAnimations` says why). SwiftUI's animations still run, so a
test that reads what one moves waits for its end state; an added row is in the accessibility
tree only once it has entered. Where the caret is shows in where typing lands, so they read it
from the field's value; one check reads the drawn `_` from pixels, for the wire from the text
system's selection to it. `TitleShot.swift` reads the `_`, the title's lines, and its contrast
from pixels: a name, typed or generated, reaches further from the background than the
placeholder's gray.

Wait with `appears()`, `disappears()`, `staysAway()`, `value(becoming:)`, and, for anything else,
`reading(_:becoming:within:)` from `Waits.swift`: XCTest's own waits spend a second before
their first check, and again between checks. Read many elements' labels or values from one
snapshot (`exerciseRowLabels`, `snapshots(where:)`): each element read on its own resolves its
query again, about 0.07 s on Xcode Cloud. Typing, key presses, and taps can return before the
app has handled them, so a read after one waits for the state it checks: `value(becoming:)` for the value, and
`Ink.withCursor(_:until:)` for where the `_` is. Tap a stepper key with `tapAtCenter()`:
XCTest's `tap()` goes to its top-left corner, on the edge of the row above, which closes it.
Tap anything that may still be moving, such as the key as it comes up, once it
`settles()`: a view takes taps where it is laid out mid-move, so a tap read from a moving
frame can land on what is arriving there.

## Every test

Before adding a test, find the closest existing one. If it proves the guarantee,
don't add another; if not, say why it doesn't.

- Tests that need UIKit are wrapped in `#if canImport(UIKit) && !os(watchOS)` so `swift test`
  on macOS compiles them out; the simulator run exercises them.
- Snapshots go through `assertThemedSnapshots(of:width:)` in `DesignSystemTests`, which owns
  the explicit width, the precision, and the appearances: dark, and dark at AX5 (the image
  named `xxxl` is `accessibilityExtraExtraExtraLarge`).
  Light renders only through `includingLight`.
  Every pixel must match within perceptual
  0.98: a looser pixel share lets a `_` move a cell or vanish unseen. Do not call `assertSnapshot`
  directly. Re-record by deleting a suite's files, or its whole folder, under `__Snapshots__/`.
- The scheme's test plan, `PlusPlus.xctestplan`, holds four settings to keep, and it is the
  only place Xcode Cloud reads them from. `DesignSystemTests` is `parallelizable: false`, as
  above. `PlusPlusUITests` is left serial: on Xcode Cloud with its classes on five clones of the
  simulator, a screenshot took about 3 s rather than 0.3 s, and each run failed a different UI
  test on timing. It pins the app language to English (US): UIKit sizes the
  system font's line height to fit the fallback fonts for the device's preferred languages, and
  Xcode Cloud's simulators list 34 of them, so unpinned text lays out taller there. Its
  `diagnosticCollectionPolicy` is `Never`: otherwise every failing run ends with `simctl
  diagnose`, which waits out its whole 600 s timeout on a simulator. Its test timeout fails a test
  after three minutes, so a hung UI test fails rather than running on; that is twice the UI
  test's budget on Xcode Cloud.
- Display name on the attribute, stable identifier on the function:
  `@Test("An in-memory container round-trips a model") func inMemoryRoundTrip()`. The
  formatter is configured to keep it that way (see `.swiftformat`).
- No sleeping in tests. Use clocks, confirmations, or injected schedulers.
- While working, run `scripts/test.sh` and the simulator tests the change touches
  (`scripts/test.sh sim <Target/Class>`). The full simulator suite runs on Xcode Cloud for every
  PR that changes the app, so don't also run it locally. After re-recording snapshots, run only their suite again.
- A bug fix comes with a test that failed before the fix.
