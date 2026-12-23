---
name: run
description: Build, install, launch, and drive the app on the iOS simulator. Use to run the app, take screenshots, switch dark mode or Dynamic Type, relaunch without rebuilding, or read the app's log, and to verify UI work visually before calling it done. Read it before any `axe` tap, swipe, or drag: several do nothing unless held long enough.
allowed-tools: Bash(scripts/run.sh:*), Bash(scripts/sim.sh:*), Bash(xcrun simctl:*), Read, mcp__xcode__XcodeOpenWorkspace, mcp__xcode__RenderPreview
---

Two scripts, run from the repo root. `scripts/run.sh` gets the app on screen; `scripts/sim.sh`
drives it once it is there.

## Launch

```sh
scripts/run.sh [name]
scripts/run.sh --stress [name]          # into a workout built to break a layout, text enlarged
scripts/run.sh --stress-started [name]  # the same, started
```

Builds Debug, borrows and boots a shared simulator (or
`PLUSPLUS_SIMULATOR="iPhone 17 Pro"`), installs and launches the app, and writes
`.build/screenshots/<name>.png`, printing its path last; Read it.

## Drive

```sh
scripts/sim.sh shots [name]             # <name>.light.png, .dark.png, .xxxl.png; about 4 s
scripts/sim.sh screenshot [name]        # one capture of whatever is on screen now
scripts/sim.sh appearance light|dark
scripts/sim.sh content-size <category>  # large is the default; accessibility-extra-extra-extra-large the top
scripts/sim.sh reset                    # light, large, keyboard not minimized; scripts/test.sh sim runs it
scripts/sim.sh relaunch                 # terminate and launch the installed build; boots the simulator if needed
scripts/sim.sh log [minutes]            # the app's own log lines plus errors and faults; last 5 minutes by default
scripts/sim.sh erase                    # erase the shared simulator held and reset it; the app is gone after
scripts/sim.sh udid                     # its id, for axe and simctl; fails once another checkout has it
scripts/sim.sh shutdown                 # shut down and give back what this checkout holds; run it when your task reports
scripts/sim.sh list                     # who holds each shared simulator, and its last use
scripts/sim.sh borrow "<type>"          # another device's simulator; prints its name
```

`shots` is the whole checklist in one command and leaves the device at the defaults. Every
`appearance` and `content-size` call waits a second before returning: UIKit animates the change
after `simctl ui` has already exited, and a capture taken straight after the raw command shows
the old state.

## One view, no simulator

While iterating on a single view that has a `#Preview`, the `xcode` MCP server's RenderPreview
renders it to a PNG without a simulator, in about a second once warm, with Xcode closed. Get a
workspace identifier from XcodeOpenWorkspace on `PlusPlus.xcodeproj`, pass the file's path
relative to the repo (`App/PlusPlusApp.swift`), and set `previewVariantOverrides` to
`{"Color Scheme": "Dark Appearance", "Dynamic Type": "AX 5"}` for the dark and largest-type
checks; the result lists every supported variant. Setup is in `docs/agent-tooling.md`. The
scripts above remain the check for the app as a whole.

What to check in the dark and XXXL images before declaring UI work done (on Dark, the app's
default, `<name>.light.png` matches `<name>.dark.png`):
- Touch targets look at least 44pt, nothing important hidden under system bars.
- No placeholder text, no labels clipped or truncated at XXXL, no glass stacked on glass.

A still says nothing about motion, and watching it play says little more: record the screen
(`xcrun simctl io <device> recordVideo <file>.mov`) and step through the frames with `ffmpeg`
(in the `Brewfile`). Recordings written this way have uneven frame timestamps, so find a moment
by what its frame shows, not by counting frames. Look at the frames full size, or cropped to the
part that moves, never scaled down: at a few hundred pixels wide, a one-frame cut goes unseen.
Looking is not
measuring: `scripts/sim.sh motion <file>.mov` lists each move's length, every frame's change,
and the pauses inside it, so a stall or a second motion on another curve shows as numbers. Where
a position matters (a row landing, rows below following), track it per frame, by its pixels in
the frames or by logging its frame during the move.

## Gotchas

- Content size is a device setting, so it survives relaunches and reboots of the simulator: a
  session that ended at the largest text size makes the next `run.sh` screenshot that size.
  Appearance is one too, which the app follows only with Automatic on.
  Use `shots`, or `reset` when finished. A UI test that fails with nothing wrong in the app is
  often the simulator: `docs/agent-tooling.md` lists the symptoms seen so far and their fixes.
- `sim.sh` has no tap layer. Taps and the accessibility tree come from
  [AXe](https://github.com/cameroncooke/AXe) (`axe touch`, `axe type`, `axe describe-ui`), which
  is on the maintainer's Mac but not in the `Brewfile`. Use it for a one-off tap or to read a
  frame. Anything multi-step, or that has to come out the same twice, belongs in a
  `PlusPlusUITests` test, and XCUITest's taps and swipes land where AXe's do not.
  Write `--udid "$(scripts/sim.sh udid)"`, never a saved id: after 30 minutes with no script run,
  the simulator can be another agent's. Where AXe falls short:
  - The workout screen, and the sheets it presents, sit inside `swipeActionsContainer()`, which
    drops a synthetic tap that goes down and up in the same instant. `axe tap` therefore does
    nothing at all there, on a button or a search field, and reads as a dead control; hold the
    touch instead, with `axe touch --down --up --delay 0.06`.
  - A capital letter in `axe type` can leave Shift held, a bare `axe key` press is dropped
    unless held with `--duration`, and `key-combo` drops intermittently.
  - `axe swipe` has to last about two seconds to register as a swipe, a drag that ends in a
    full swipe holds the touch for about fifteen seconds and no other AXe command can open a
    session until it lets go, and accessibility reads time out often.
- `log` is quiet on a healthy run: the app logs a notice when keeping the screen on changes,
  and an error or fault when its store fails to open or load. Errors reading
  "Connection interrupted" timestamped at a simulator shutdown are the app losing its XPC
  connections, not a bug.
- A Live Activity: `simctl`'s screenshot, which `sim.sh` takes, leaves the Dynamic Island out;
  `axe screenshot --udid <udid> --output <file>` shows it. A new simulator draws none until
  Allow is tapped on the Lock Screen's card. `axe touch -x 201 -y 32 --down --up --delay 1.2`
  long-presses the island open; `axe button lock --duration 0.3`, twice, locks the screen.

## Troubleshooting

- `Timeout waiting for screen surfaces` from `screenshot` or `shots`: the simulator is shut
  down. `scripts/sim.sh relaunch` boots it and relaunches the app.
- `Process spawn via launchd failed because device is not booted` from `log`: same fix.
- `no built app at .../PlusPlus.app/Info.plist; run scripts/run.sh first`: `relaunch` reuses the
  Debug build in `.build/DerivedData`, and there is none yet.
- A UI test whose keyboard never rises, or sits below the screen: one `axe type` keystroke
  turns keyboard minimization on. Run `scripts/sim.sh reset` between AXe and a UI test;
  `scripts/test.sh sim` does.
