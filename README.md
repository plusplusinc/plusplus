# PlusPlus

A workout tracker for incrementing yourself. Native iOS and watchOS. Swift 6, SwiftUI,
SwiftData + CloudKit, iOS 27 and up.

## Getting started

```sh
brew bundle              # readable build output; scripts/lint.sh fetches its pinned tools
open PlusPlus.xcodeproj
```

No generation step. The project is committed, `App/` is a buildable folder, and the code lives
in one local Swift package, so a file on disk is in the build.

The project signs with the PlusPlus team. To run on a device with your own team, override it
in `Config/Local.xcconfig` (gitignored):

```
DEVELOPMENT_TEAM = XXXXXXXXXX
```

## Everyday commands

```sh
scripts/test.sh          # package tests on macOS, no simulator
scripts/build.sh         # app for the simulator, compact diagnostics
scripts/test.sh sim      # everything on the simulator, including snapshots
scripts/run.sh           # build, install, launch, screenshot
scripts/device.sh        # the same on the iPhone, else an install link
scripts/sim.sh shots     # light, dark, and XXXL screenshots of the running app
scripts/lint.sh --fix    # SwiftFormat, SwiftLint, US English
```

## Layout

| Path | What lives there |
| --- | --- |
| `App/` | Entry point and screens. |
| `Packages/Sources/WorkoutStore` | Exercises and other domain types; the SwiftData container and storage modes. |
| `Packages/Sources/DesignSystem` | Design tokens and shared components. SwiftUI only, no domain knowledge. |
| `Config/` | Every build setting, as xcconfig. Nothing lives in the pbxproj. |
| `scripts/` | Build, test, lint, and run, shared by humans, agents, and CI. |
| `ci_scripts/` | Xcode Cloud hooks. |
| `.github/` | The PR check, its no-code list, the PR template, and the rulesets. |
| `.claude/` | Agent rules, skills, and hooks. See `docs/agent-tooling.md`. |

The dependency rules between the packages are the architecture; they are spelled out in
[CLAUDE.md](CLAUDE.md), which is also what agents read first.

## Status and contributing

Early: the app launches into the workout your routine has up until you do it, unless you were away only briefly, else the workout you last opened or edited (your Workouts list if you
finished one since), or an empty one, which you can name and add built-in exercises to, each with its own sets, reps or time, weight, and rest,
set in a sheet, and put in order by holding and dragging them. Every change saves on the phone, an
unnamed workout is named for its exercises, and nothing syncs yet. The ++ drawer switches
between your latest workouts, starts a new one, and opens the Workouts screen, which lists them
all with each one's length and the muscles it works, filters them by muscle, equipment, and
length, and opens one with a tap. Routine picks the days you train and puts workouts in an order, in turn or shuffled, the next one up on your next training day until you do it. Start runs a workout, logged set by set
with a tap, moving on through its exercises in order, from the phone or the Apple Watch. Status, architecture, and the branching rules are in
[CLAUDE.md](CLAUDE.md); the PR check in
[docs/pr-check.md](docs/pr-check.md); Xcode Cloud and TestFlight builds in
[docs/xcode-cloud.md](docs/xcode-cloud.md).
