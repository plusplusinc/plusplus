---
paths: ["Packages/Sources/WorkoutStore/**"]
---

# Persistence: SwiftData

`WorkoutStoreContainer` owns where and how data is stored, not what: it takes a `Schema`.

The store will sync through CloudKit, which constrains the schema at runtime, not compile
time. Every `@Model` follows these from the start:

- Every property is optional or has a default value.
- No `@Attribute(.unique)` and no `#Unique`.
- Relationships are optional and declare an inverse.
- Store enums as raw strings, and decode unknown values to a fallback, so a newer version's row
  degrades instead of crashing. A save leaves such a value as stored until that field changes
  here: write it only where the stored one reads differently (`update(_:to:unreadAs:)`,
  `Set.stored(over:)`, `PlanNumbers.reads`).

`Store` is the one `@ModelActor`, opened by `Store.open` with its own schema, versioned: each
stored shape a phone may hold is a `VersionedSchema` (`StoreSchemaV32` to `V36`; older ones are
gone, but rows first stored under them remain, so their nils still have to read), with a
lightweight stage between in `StoreMigrationPlan`; a renamed model needs its rows moved:
a plain rename drops them silently. Staged migration refuses a store whose shape matches none of the plan's versions, so a shipped version
never changes: a stored change is a new version, a new stage, and a test that opens the last
shape, written on disk, under it (`StoreUpgradeTests`). Its `Stored…` models are internal:
`Workout`, a value, crosses the boundary, and the store diffs its rows by id,
so a row's identity is stable. A row carries its
`position`, since a relationship is unordered, and its plan: `sets`, `reps`, `seconds`, or (V30) `distance` (apart,
so a number keeps its meaning if the measure changes), and `weight`, with
each unit's raw string. Each is optional; nil is never stored: a row saved
before plans existed reads as its exercise's default, field by field, as does a value out of
range or for another measure; a weight never stored, or in an unknown unit, reads as the
exercise's starting weight in the app's unit. A
saved weight keeps its own unit, however it shows (`Weight+Shown.swift`). Since V7 a row also carries its rest: `rest`, the seconds the
user last set, nil if never, and `isRestAuto`, true while rest follows the target, which
keeps `rest` for when Auto goes off; and its superset's `roundRest` and `isRoundRestAuto`, the
same on every member, nil and true on a plain row. A rest out of range reads as never set.
Since V26 it also holds each set's own numbers, flagged for whether
they count (`SetValues`). Every save stores every row's plan. A row's `supersetID`
joins it to adjacent rows sharing it, and its `sectionID` (V36) is one of its workout's
`sectionIDs`, all nil without sections. A workout is normalized as it loads
(`normalizeSections()`). Writes save through `saveOrRollback(_:)`, which undoes a failed
one; an actor's context never autosaves. A workout without name, rows, or sections is deleted; a save
marks it edited (`editedAt`). Opening one (`openWorkout`) marks it opened (`openedAt`).

`WorkoutSession`, stored as `StoredWorkoutSession`, holds its workout's id, not a relationship, and
the workout's name as it was, so renaming or deleting the workout leaves it. It has no status:
its start, the moment it was paused, the seconds paused before, and its end make it running,
paused, or finished, and its time follows. Since V14 it
keeps each pause's times (`pauseTimes`), its Health type from Finish, and Health's id. Its sets (`LoggedSet`, stored as `StoredLoggedSet`, a cascade relationship) each
keep their row's id, exercise id and, since V9, name, round, side (`Side`'s raw string, unknown reading as
nil), and numbers as done beside those planned, each measure and weight apart as a row's
are, with a `position` for the order logged, (V11) its rest's start and change, (V12) the
seconds +15 s added (`timeAdded`), (V13) its rest's skip (`restSkippedAt`), and (V36) its section's id and name that day; `save(_ workoutSession:)` diffs them by id, as a workout's rows.
It keeps the count under way (`SetCount`, V12), the current set's own numbers (V21), a jump (V32), and the subroutine it counts for (V33).
Each `StoredWeekPlan` is a subroutine: days, order, ordering, draw, (V27) the pass carried, (V31) times, and (V33) name and `position`;
`Routine` works out what is up.

A row's `exerciseID` resolves through `ExerciseList`, the customized built-ins (V10) and the `StoredExercise`s, each
with a `note` (V22) that Clear keeps and a `kind` (V23), a created one with `dumbbells` (V34); a row
it can't resolve is left out, and kept by saves. `deleteExercise` removes its rows too.
`StoredLastNumbers` holds what an exercise was last set at, for its next add (`LastNumbers`).
`StoredExerciseComment` (V35): an exercise's comments, by its id, kept whatever happens to its workouts.
`StoredEquipment`: the person's pieces, with (V25) a `property`, and (V29) any own `weightUnit`.
