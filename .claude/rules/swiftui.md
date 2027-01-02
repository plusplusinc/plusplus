---
paths: ["App/**", "Packages/Sources/DesignSystem/**", "Packages/Sources/ColorTokens/**", "WorkoutActivity/**", "PlusPlusWatch Watch App/**"]
---

# SwiftUI and design system

Leaf views take plain values and closures so they preview and snapshot without a store.

- No raw colors, spacing, font sizes, or corner radii at call sites. Use `Color.pp(.token)`,
  `Font.pp*` or a `.pp*Font()` modifier, `Spacing`, and `Radius` from `DesignSystem`. If a
  token is missing, add a `ColorToken` case and its colorset.
  A gray is one of `GrayScale`'s seven steps; an eighth is the maintainer's call.
  Green (`accent`) is active: data, and controls that make something
  (`makesSomething()`). Purple (`done`) is done: a finished exercise's node, the bars of
  the sets logged, their numbers in a sheet, and a timed set's key filling (`KeyFill`). Sets to do are `toDo`, the rail's gray. A resting row shows its
  bars only once started and until finished, at its detail line's trailing end.
  Blue (`railJoin`) marks something arriving: a row joining a rail, a superset a node's drag
  just made, and a generated name typing into the title, for the moment it arrives; nothing
  rests in it. Whatever the rail draws keeps at least 3:1 on
  `background` and on `surface`, where a held superset shows. With Increase Contrast on, words keep
  4.5:1 and marks 3:1 (`IncreaseContrastTests`); with Differentiate Without Color on, what color
  says has a shape (`SolidOrOutline`). Off, neither changes a pixel.
- Numbers on a row's detail line and in a sheet's values are SF Mono, set with
  `AttributedString.monoNumbers(_:font:)`; the words around them stay in the system font.
- Every font token scales with Dynamic Type: built on a `Font.TextStyle`, or sized with
  `@ScaledMetric(relativeTo:)` when the design sits between two styles.
- Let the system wrap text and measure what it laid out (a hidden copy, or the view's own
  layout); never work wraps or line counts out from character widths, which emoji, CJK, and
  glyphs SF Mono lacks break.
- The one UIKit text view (`TitleTextView`) writes the title, for what `TextField`
  doesn't expose: sizing from its own layout, refusing Return before a newline lands, and
  placing its `_` (other fields: the system caret).
- Prefer stock components for navigation, toolbars, and sheets; the system applies Liquid Glass
  there. Do not set `UIDesignRequiresCompatibility`.
- Anything that shows and hides beside or above other content keeps
  its room laid out and fades, so nothing near it moves or rewraps as it comes and goes. A card
  leaving for good closes its room by `CutAway`; with Reduce Motion, fades, then closes
  unanimated (`afterCardCrossfade`). Before "When it works", step through a slice's changes
  and look at what moves.
- Every tappable element other than a `Button` gets `.accessibilityAddTraits(.isButton)`;
  icon-only controls get `.accessibilityLabel`; decorative images get
  `.accessibilityHidden(true)`, but a view already `.hidden()` gets nothing more: the modifier
  gives the empty view an unlabeled element of its own. What must leave automation's tree
  goes through `accessibilityShown(_:)`: marked
  `accessibilityHidden`, it stays in the tree `axe describe-ui` reads.
- Motion and haptics come from `Tokens+Motion.swift` (the Watch's haptics, `WatchHaptic`): the
  token named for what the motion is for (`.tapChange`, `.nudge`, `.scroll`, `.fade`) or the
  moment (`.picked`, `.made`), else `.snappy`; never a bare `withAnimation` or the default
  spring. Choreography (`SetMotion`, `RailEntry`, `WatchMotion`) keeps its type. A longer
  motion that has to stop dead, as End's shrink (`endBeat`), eases out on a timing curve:
  `.snappy`'s tail read slow.
- With Reduce Motion, replace or drop the motion (usually with a crossfade), never the haptics:
  gate animations and transitions on `accessibilityReduceMotion`, not `sensoryFeedback`.
- Every new component gets a `#Preview` and goes through `assertThemedSnapshots`.

## Where each feature is described

How each part looks, moves, sounds, and reads to VoiceOver is in the doc comments of the types
that draw it, its timings in named constants. Change them with the feature.

- Start, End, and the current exercise: `WorkoutScreen+LiveWorkout.swift`, `CurrentExercise.swift`,
  `RowLabel.swift` (`RowFocus`, `SetLine`, `CaptionLine`), `GrowingName`, `RailStack`, `RailEntry` (joining a rail).
  Their beats are `LiveWorkoutPhase`'s `starting` and `ending`, on a log's `SequenceTask`; Start's scroll to the top waits on `ScrollBeat.settled(after:orWhen:)`.
- The key at the bottom: `LiveWorkoutKey`, `WorkoutScreen+Key.swift`,
  `PrimaryKeyButtonStyle.swift`, `PrimaryKeyBar.swift`, `KeyTab`. A finish: `WorkoutScreen+Ending.swift`, `+LeftOpen.swift`, `FinishBurst`. A log: `FinishedView`, `FinishedList`, `FinishedRow`, `FinishedExerciseSheet` (`SetsDraft`); turning into the workout, `PageTurn`, `FinishedHead`, `WorkoutMenu`. The key's swap as its kind changes:
  `KeyTray`, drawn by `KeyTravel`.
- Logging a set and moving on to the next exercise: `WorkoutScreen+Logging.swift` (`play(_:leadingTo:)`,
  the one entry that shows a stored log), `SetMotion`, `RailPulse`, `SetBeat` in `RailRow.swift`.
  Where a workout is and what a log leads to are `LiveWorkout`'s, and where the screen is in
  showing a log `LiveWorkoutPhase`'s, in `WorkoutRules`; its timed beats run on the screen's
  `SequenceTask`.
- Heart rate: `HeartRateButton`, `HeartMark`, `HeartRateCard`; a ride's target, `HeartRateBar`, `HeartRateTargetRow`.
- Rests: `WorkoutScreen+Resting.swift`, `+RestDrawn.swift`, `RestBlock`, `SlotCount`, `LiveWorkoutRest`. "Start in"
  and a timed set's count: `WorkoutScreen+Timing.swift`, `TimedSet`; keys, `CountKeys`.
- Dragging a row, its menu, supersets: `RailDrag`, `RailMenuDrag`, `RailLiftGesture`, `RailAutoscroll`, `LoopPen`
  (`LoopHeads.swift`), `RailPairing`, `RailWell.swift`, `RailRegroup`, `RailStrokes.swift`.
- Sections: `WorkoutScreen+Sections.swift`, `+Naming.swift`, `SectionHead`, `Rail+Cards.swift`.
- The Watch: `SetPage`, `AroundPages.swift`, `WatchKey`, `WatchMotion`, `WatchFace`.
- The Lock Screen card, the island, and the Watch's Smart Stack card: `LockScreenCard`,
  `ActivityParts.swift` (`NextText`, `rolls(on:reduceMotion:)`), `WorkoutActivityWidget`, in
  `WorkoutActivity/`. What they show is `LiveWorkout.activityState(at:heartRate:hadHeartRate:locale:)`'s, and
  past a count's end `WorkoutActivityState.drawn(isStale:)`'s.
- Drawer, Workouts: `SideDrawer`, `DrawerPhase`, `DrawerSwipe`, `DrawerMenu`, `DrawerButtonStyle`,
  `WorkoutsScreen`, `WorkoutRow`, `LengthSheet`, `NeedsHeader`. The drawer's mark and its trip: `drawerMarks()`, `DrawerTripMotion`,
  `AppSession.show(_:after:throughDrawer:markWait:)`. Routine: `RoutineScreen`, `SubroutineCard`, `DayToggles`, `SubroutineRow`, `RowArrival`, `CardArrival`, `OrderTurn`, `WorkoutNext`; `NameAlerts`, `TimeSheet` (`FittingSheet`), `TimeCard`, `ClockWheel`.
- Log: `LogScreen`, `+Calendar`, `+List`, `LoggedWorkoutScreen`, `DayCalendar`, `DayGrid`, `LogRow`,
  `PillButtonStyle`, `WorkoutLog`, `LogWeeks`, `PromptRow`, `CutAway`. Add, Swap exercise, Customize: `ExercisePicker`, `SwapScreen`, `ProgressionList`, `ProgressionCard`, `ProgressionPicking`, `AddToProgressionScreen`, `ExerciseListView`, `CustomizeScreen`,
  `ExerciseForm`, `ProgressionsScreen`, `EquipmentChecklist`, `EquipmentEditor`, `BarSearchField` (`BarSearchPhase`), `FilterBar`, `ChipSheet`, `LevelSheet` (`RangeSlider`), `FilterButtonRow`, `CreateLabel`.
- The title, the day in the bar (`WorkoutDay`, `BarDay`, `BarEnd`), its small copy (`BarTitle`), and a generated name typing in: `TitleTextView`, `EditableTitle+Typing.swift`,
  `SuggestionTiming`. The exercise sheet: `ValueRow`, `ValueRuler` (`RulerScale`), `TimePiece`,
  `PlanValueRow`, each set's `SetSteps`, `SegmentedChoice`, `SideChoice`, `PiecedValue`, `ExerciseSheet.swift`, its words `ExerciseWords` (`SheetRise`): cues `CuesCard`, `CuesPage`, comments `CommentsCard`, `CommentsPage` (`ListOnKeyboard`), sets `SheetSets`; a set's, `SetSheet`. The current exercise's
  numbers: `CurrentFigures`, sized by `CurrentFigure`; `LoggedSets`.
- Settings: `SettingsSheet` (`HealthChoice`), `ReminderChoice`, `CalendarChoice`, `AppWeightUnit`, `AboutScreen`, `SettingRow`, `ReminderOptions`, `CalendarOptions`, `AppearanceOptions`, `InfoRow`, `PhoneScheme`,
  `Appearance`, `Look`, `Palette`, `sheetGround(filled:)`. Under every bar: `headerGround()`.

## Pitfalls

The code at each named spot works around it.

- An animated `scrollTo` in the same transaction as a layout change holds the change back until
  the scroll has nearly landed. Scroll at once and draw the content lifted by an `Animatable`
  offset that runs to 0 (`GrowthLift`).
- An offset or stroke that has to move with animating rows is an `Animatable` modifier or
  `Shape` worked out from the rows' layout, on the same transaction. A plain `.offset` runs
  ahead of the rows, and a stroke drawn from an animating row's measured size jumps to its end
  (`GrowthLift`, `RailDrawing`).
- A state set inside `withAnimation` already holds its end value; what is drawn mid-animation
  only an `Animatable` sees. To read it back, record it from a modifier that draws with it: an
  `Animatable` modifier that only passes its content through has its body skipped
  (`DrawerSlide`).
- Stack views whose heights animate in a custom `Layout` (`RailStack`), not a `VStack`, which
  places the views below from stale heights and then jumps.
- Time a beat from the animation's start with `Task.sleep(for:tolerance: .zero)`, not from
  `withAnimation`'s completion, which fires frames after the motion stops. A logged set's
  beats sleep to deadlines from the sequence's start (`beat(until:)`).
- Enter a logged set's `LiveWorkoutPhase` in the tap's own transaction, never with animations
  disabled: disabled, the last set's room went at once and the list jumped to its top
  (`play(_:leadingTo:)`).
- A value that has to change inside a motion's animated transaction is state of its own, not
  derived: derived from the phase, the close's room went to the landing and back to 0 in one
  turn, never changed inside the close's animation, and the list jumped (`closingRoomTop`). So is
  one that a disabled transaction ahead of the motion changes the phase under: derived,
  `isMakingRoom` flipped in End's disabled set-back, not in its shrink, and an End that took over
  a sequence lost its room for a frame.
- Never clear state that must hold for a motion from `withAnimation`'s completion: SwiftUI
  sometimes runs it before the first frame. Change a count on the motion's own animation
  and read the animated value against its target (`listResizes(_:)`).
- Compare recordings from an install's second run: the first runs late.
- A `keyframeAnimator` whose initial value follows its trigger runs from the new value to the
  new value, and the view snaps. Animate a state that flips with its trigger with
  `.animation(_:body:)` on the view that draws it. A keyframe timeline ending on a
  `MoveKeyframe` rests on the value before it.
- Words that stay the same across states stay in one `Text` whose string changes; a view-builder
  branch per state crossfades even identical words. A view that replaces another gets its own
  `.id`, or a view put back mid-transition revives the one going.
- A reaction's change lands outside the update it reacts to: a view gone and back in one update
  is drawn with its old `@State` first, and pops; a reaction's `withAnimation` can run under
  another change's animation, none included (the key's turn beside Pause). Draw from state
  already right in `body` (`KeyTray`), and set a motion's pace where it is drawn (`keySwap`).
- In a view that crossfades by identity, read state into locals before the content closure;
  read through `self`, the outgoing copy redraws with the new state.
- Pass an optional view as a value (`x.map { … }`), never through an `if let` in a
  `@ViewBuilder`, which builds a view that is never nil.
- Never add or remove a toolbar item to show or hide it: keep the item and fade its content.
- A row's `.transition` goes after its other modifiers: `Rail`'s dropped it.
- Controls in a navigation bar or `safeAreaBar` are hosted apart from the screen and ignore
  `accessibilityHidden`: behind the drawer each applies `.hiddenBehindDrawer()`. A bar item's
  elements update only with its host's state, so their state lives there (`BarSearchField`'s
  `phase`). A
  `TimelineView` in a navigation bar item looped layout with a count,
  stalling it: the time key ticks from a task (`LiveWorkoutTimeKey`).
- iOS 27 draws every `confirmationDialog` as a popover at its view, without
  its cancel button; a centered question is an `alert`.
- A horizontal scroll view's offset set before the room around its content is laid out stays on
  the content it showed as the room arrives: the ruler's line sat half its width past the value.
  Place a value by a scroll anchor, a fraction of the content (`RulerScale.anchor(of:)`), which
  holds at any width, and set offsets only once laid out.
- A scroll view laid out while hidden (opacity 0) gets its UIKit view only when first drawn,
  starting at an offset from an earlier layout pass, not SwiftUI's current one. Build it only while it shows
  (`ValueRuler.shown(_:)`).
- A lazy stack laid out again at a new text size puts back the scroll
  offset it had over the scroll anchor. Give it an identity per size (`.id(spacing)`).
- A scroll asked from `onScrollGeometryChange` to a content's new end can stop at the old end:
  the growth is reported before the scroll view takes it. Follow every change short of the end once the following has begun (`keepEndInView`, `EndFollow`).
- A sheet's `.height` detent measures inside its safe area: grow it by the content's overflow
  alone (`ExerciseSheet.fit(_:)`). A floating one gets that room, as a safe area. Keep the
  height it leaves a detent until it arrives, or it jumps in one frame (`SheetFit`).
- `ViewThatFits` on the workout screen hung the app as the title took focus; use a small
  `Layout` (`FigureLayout`).
- A hold on a row in a scroll view is a UIKit long press (`RailLiftGesture`) outside the row's
  SwiftUI tap and swipe actions: SwiftUI's stops the scrolling, and inside a SwiftUI tap UIKit's
  never begins. One opening a menu is `RailMenuDrag`.
- An edge swipe is a pan that checks where it began (`DrawerSwipe`):
  `UIScreenEdgePanGestureRecognizer` never begins on the simulator's synthesized touches.
- `SensoryFeedback.alignment` plays nothing on iPhone; a tick is `.slotPassed`.
