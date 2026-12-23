# Record contract

Each row of `public.records` is one stored row of the app: `kind`, `key` (the row's own id as
text), `format`, and `payload`, a JSON document. Every kind is at format 1. A document copies
the stored model's fields one for one, under their Swift names, raw strings as stored, so a value
this build of the server can't read is still kept. The stored models are `StoreSchemaV25` and
the models it names, in `Packages/Sources/WorkoutStore`.

The JSON files here are one full payload per kind. The server's tests read the workout, session,
and exercise fixtures; the app's tests are to decode all six once the app uploads.

| `kind` | `key` | Document (fixture) |
|---|---|---|
| `workout` | `StoredWorkout.id` | `name`, `editedAt`, and `rows` in order, each a `StoredWorkoutExercise`'s fields but `position` and `workout`, plus `exerciseName` ([workout.json](workout.json)) |
| `workoutSession` | `StoredWorkoutSession.id` | a finished one's `workoutID`, `workoutName`, `startedAt`, `endedAt`, `pausedSeconds`, `pauseTimes`, `activity` (`healthActivity`), and `sets` in order, each a `StoredLoggedSet`'s fields but `position` and `workoutSession` ([workoutSession.json](workoutSession.json)) |
| `exercise` | `StoredExercise.id`, `"created:<uuid>"` | its nine fields ([exercise.json](exercise.json)) |
| `customization` | `StoredCustomization.exerciseID`, a built-in's slug | its ten fields ([customization.json](customization.json)) |
| `equipment` | `StoredEquipment.id`, `"equipment:<uuid>"` | its four fields ([equipment.json](equipment.json)) |
| `weekPlan` | `StoredWeekPlan.id` | its eight fields ([weekPlan.json](weekPlan.json)) |

Encoding: `JSONEncoder` with sorted keys. Dates are ISO 8601 in UTC with fractional seconds
(`"2026-12-15T11:42:07.000Z"`). UUIDs are as Swift writes them, upper case; readers compare
them ignoring case. A nil optional is left out, and a reader takes a missing key and `null` the
same. `weekPlan.shuffleSeed` is a 64-bit integer that JavaScript can't hold exactly, so the
server never reads it; Postgres keeps it exactly.

One field is for readers and is not stored on the phone: a workout row's `exerciseName`, the
name the app shows for it now (a built-in is stored by its slug alone and can be renamed by a
customization, so the server keeps no list of built-ins). A restore ignores it.

The time zone the AI app's answers show dates in is the account's, not a record's, so a trip
changes one row instead of every session's document. The app sets it on sign-in and whenever
the phone's zone changes, with an upsert of its own row through the Data API:
`POST /rest/v1/account_settings` with `Prefer: resolution=merge-duplicates` and the body
`{"time_zone": TimeZone.current.identifier}` (the owner comes from the token). With none set,
answers are in UTC and say so; an AI app may also ask for a zone.

The tables refuse a key over 200 characters, a payload over 256 kB, and a record past an
account's 50,000th, with an error naming the limit.

A delete is an upsert that sets `deleted_at` and keeps the last payload. Readers never show a
deleted record, and skip a format they don't know or a raw value they can't read, saying how
many they skipped, rather than failing the whole answer.

Never sent: `StoredWorkoutSession.healthWorkoutID`, Apple Health's id for the workout (the
table refuses a payload holding it at any depth), and heart rate, which the store never holds. A session in
progress is not a record until Finish, so its live state (`pausedAt`, `count…`, `own…`) is
never sent either.
