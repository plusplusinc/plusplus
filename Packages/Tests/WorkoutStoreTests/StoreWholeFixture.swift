import Foundation
import SwiftData
@testable import WorkoutStore

/// A store in V26's shape holding one of everything the app stores, all of it made up: two
/// pieces of equipment, two created exercises, a built-in renamed and one with a note, two
/// workouts, a week plan on Shuffle, two finished sessions, and one in progress.
struct StoreWholeFixture {
    /// A workout's row, with its exercise's id and the name a set of it was logged under.
    struct Row {
        let id = UUID()
        let exercise: String
        let name: String
    }

    let sandbag = Equipment.newID()
    let sliders = Equipment.newID()
    let garageID = UUID()
    let shortID = UUID()
    let goneID = UUID()
    let bench = Row(exercise: "barbell-bench-press", name: "Barbell bench press")
    let curl = Row(exercise: "biceps-curl", name: "Strict curl")
    let carry = Row(exercise: CreatedExercise.newID(), name: "Sandbag carry")
    let lunge = Row(exercise: CreatedExercise.newID(), name: "Slider lunge")
    let plank = Row(exercise: "plank", name: "Plank")
    let pushUp = Row(exercise: "push-up", name: "Push-up")
    let superset = UUID()
    let finishedID = UUID()
    let earlierID = UUID()
    let runningID = UUID()
    let healthID = UUID()

    static let garageName = "Long Saturday in the garage, doors open"
    static let shortName = "Ten minutes before the school run"

    static func at(_ seconds: Double) -> Date {
        Date(timeIntervalSinceReferenceDate: seconds)
    }

    private static func reps(_ reps: Int, _ weight: Weight? = nil) -> SetNumbers {
        SetNumbers(target: .reps(reps), weight: weight)
    }

    private static func time(_ seconds: Int, _ weight: Weight? = nil) -> SetNumbers {
        SetNumbers(target: .time(seconds: seconds), weight: weight)
    }

    /// A set of `row` done at `done`, planned at `planned`, logged `clock` seconds into a
    /// workout started at `start`.
    private static func set(
        _ row: Row,
        round: Int = 1,
        side: Side? = nil,
        _ done: SetNumbers,
        of planned: SetNumbers,
        clock: Double,
        from start: Double = 1000,
    ) -> LoggedSet {
        var set = LoggedSet(
            row: row.id,
            exerciseID: row.exercise,
            exerciseName: row.name,
            round: round,
            side: side,
            numbers: done,
            plannedNumbers: planned,
            loggedAt: at(start + clock + 0.5),
        )
        set.clockWhenLogged = clock
        return set
    }

    /// The finished garage session's sets: reps in kilograms and in pounds, a timed set past its
    /// plan with time added, and a round done a side at a time.
    private func garageSets() -> [LoggedSet] {
        let sixty = Self.reps(10, Weight(60, .kilograms))
        let heavier = Weight(65, .kilograms)
        let bag = Weight(30, .kilograms)
        let curled = Self.reps(11, Weight(27.5, .pounds))
        var sets = [
            Self.set(bench, sixty, of: sixty, clock: 9),
            Self.set(curl, curled, of: Self.reps(12, Weight(25, .pounds)), clock: 58),
            Self.set(bench, round: 2, Self.reps(7, heavier), of: Self.reps(8, heavier), clock: 140),
            Self.set(carry, Self.time(55, bag), of: Self.time(40, bag), clock: 340),
            Self.set(lunge, side: .left, Self.reps(8), of: Self.reps(8), clock: 440),
            Self.set(lunge, side: .right, Self.reps(7), of: Self.reps(8), clock: 470),
        ]
        sets[0].restAdjustment = -15
        sets[1].restSkippedAt = 71
        sets[3].timeAdded = 15
        return sets
    }

    /// The sessions as they read back, made once so each set keeps its id. The garage one is
    /// finished, paused once, and saved to Apple Health. An earlier one's workout is gone. The
    /// short one is in progress, its second plank counting with time added.
    func sessions() -> [WorkoutSession] {
        var finished = WorkoutSession(
            id: finishedID,
            workoutID: garageID,
            workoutName: Self.garageName,
            startedAt: Self.at(1000),
            pausedSeconds: 60,
            pauses: [DateInterval(start: Self.at(1100), end: Self.at(1160))],
            endedAt: Self.at(1600),
            sets: garageSets(),
            healthActivity: .traditionalStrength,
        )
        finished.healthWorkoutID = healthID
        let earlier = WorkoutSession(
            id: earlierID,
            workoutID: goneID,
            workoutName: "Hotel room, no kit",
            startedAt: Self.at(500),
            endedAt: Self.at(700),
            sets: [Self.set(pushUp, Self.reps(20), of: Self.reps(15), clock: 20, from: 500)],
        )
        let held = Self.time(45)
        let running = WorkoutSession(
            id: runningID,
            workoutID: shortID,
            workoutName: Self.shortName,
            startedAt: Self.at(2000),
            sets: [Self.set(plank, held, of: held, clock: 55, from: 2000)],
            count: SetCount(
                set: PlannedSet(row: plank.id, round: 2, side: nil),
                startClock: 120,
                added: 15,
            ),
        )
        return [finished, earlier, running]
    }
}

/// Writing it, field by field, under V26's models alone.
extension StoreWholeFixture {
    /// Writes the store at `url`, `sessions` among it.
    func write(_ sessions: [WorkoutSession], at url: URL) throws {
        let schema = Schema(versionedSchema: StoreSchemaV26.self)
        let old = try ModelContainer(
            for: schema,
            configurations: ModelConfiguration(schema: schema, url: url),
        )
        let context = ModelContext(old)
        writeExercises(in: context)
        writeWorkouts(in: context)
        for session in sessions {
            write(session, in: context)
        }
        let plan = StoreSchemaV20.StoredWeekPlan(id: UUID())
        plan.trainingDays = "2,4,6"
        plan.workoutOrder = [garageID, shortID].map(\.uuidString).joined(separator: ",")
        plan.editedAt = Self.at(40)
        plan.ordering = "shuffle"
        plan.shuffleSeed = 11
        plan.shuffleRound = 2
        plan.shuffleRoundStart = Self.at(41)
        context.insert(plan)
        try context.save()
    }

    /// The pieces, the created exercises, a built-in renamed, and a built-in with a note.
    private func writeExercises(in context: ModelContext) {
        for (id, name, property) in [(sandbag, "Sandbag", "weight"), (sliders, "Sliders", nil)] {
            let piece = StoreSchemaV25.StoredEquipment(id: id.rawValue)
            piece.name = name
            piece.createdAt = Self.at(1)
            piece.property = property
            context.insert(piece)
        }
        let carried = StoreSchemaV23.StoredExercise(id: carry.exercise)
        carried.name = carry.name
        carried.muscleGroups = "legs,core"
        carried.equipment = sandbag.rawValue
        carried.measure = "time"
        carried.kind = "conditioning"
        carried.createdAt = Self.at(2)
        carried.note = "Chalk first"
        context.insert(carried)
        let lunged = StoreSchemaV23.StoredExercise(id: lunge.exercise)
        lunged.name = lunge.name
        lunged.muscleGroups = "legs"
        lunged.equipment = sliders.rawValue
        lunged.isPerSide = true
        lunged.createdAt = Self.at(3)
        context.insert(lunged)
        let renamed = StoreSchemaV23.StoredCustomization(exerciseID: curl.exercise)
        renamed.changed = "name"
        renamed.name = curl.name
        renamed.editedAt = Self.at(4)
        context.insert(renamed)
        let noted = StoreSchemaV23.StoredCustomization(exerciseID: plank.exercise)
        noted.note = "Ribs down"
        noted.editedAt = Self.at(5)
        context.insert(noted)
    }

    /// The garage workout: bench with each set at its own reps and kilograms, joined to a curl
    /// in pounds on a round's rest set by hand; a timed carry of the sandbag with its own rest;
    /// a lunge a side at a time. And the short one: a plank whose times differ.
    private func writeWorkouts(in context: ModelContext) {
        let garage = StoreSchemaV26.StoredWorkout(id: garageID)
        garage.name = Self.garageName
        garage.editedAt = Self.at(20)
        garage.openedAt = Self.at(21)
        context.insert(garage)
        let short = StoreSchemaV26.StoredWorkout(id: shortID)
        short.name = Self.shortName
        short.editedAt = Self.at(30)
        context.insert(short)
        let placed = [(bench, garage, 0), (curl, garage, 1), (carry, garage, 2), (lunge, garage, 3)]
        let rows = (placed + [(plank, short, 0)]).map { row, workout, position in
            let stored = StoreSchemaV26.StoredWorkoutExercise(
                id: row.id,
                exerciseID: row.exercise,
                position: position,
            )
            context.insert(stored)
            stored.workout = workout
            return stored
        }
        (rows[0].sets, rows[0].reps, rows[0].weight) = (4, 10, 60)
        rows[0].weightUnit = WeightUnit.kilograms.rawValue
        (rows[0].setReps, rows[0].isRepsVariable) = ([10, 8, 6, 6], true)
        (rows[0].setWeights, rows[0].isWeightVariable) = ([60, 65, 70, 70], true)
        (rows[1].sets, rows[1].reps, rows[1].weight) = (4, 12, 25)
        rows[1].weightUnit = WeightUnit.pounds.rawValue
        for row in rows.prefix(2) {
            row.supersetID = superset
            row.roundRest = 80
            row.isRoundRestAuto = false
        }
        (rows[2].sets, rows[2].seconds, rows[2].weight) = (3, 40, 30)
        rows[2].weightUnit = WeightUnit.kilograms.rawValue
        (rows[2].rest, rows[2].isRestAuto) = (45, false)
        (rows[3].sets, rows[3].reps) = (2, 8)
        (rows[4].sets, rows[4].seconds) = (3, 45)
        (rows[4].setSeconds, rows[4].isSecondsVariable) = ([45, 40, 30], true)
    }

    /// `session` and its sets, as V26's build stored them.
    private func write(_ session: WorkoutSession, in context: ModelContext) {
        let stored = StoreSchemaV21.StoredWorkoutSession(id: session.id)
        stored.workoutID = session.workoutID
        stored.workoutName = session.workoutName
        stored.startedAt = session.startedAt
        stored.endedAt = session.endedAt
        stored.pausedSeconds = session.pausedSeconds
        stored.pauseTimes = session.pauses.flatMap { [$0.start, $0.end] }
        stored.healthActivity = session.healthActivity?.rawValue
        stored.healthWorkoutID = session.healthWorkoutID
        stored.countRowID = session.count?.set.row
        stored.countRound = session.count?.set.round
        stored.countStartClock = session.count?.startClock
        stored.countAdded = session.count?.added ?? 0
        context.insert(stored)
        for (position, logged) in session.sets.enumerated() {
            let set = StoreSchemaV21.StoredLoggedSet(id: logged.id)
            set.rowID = logged.row
            set.exerciseID = logged.exerciseID
            set.exerciseName = logged.exerciseName
            set.position = position
            set.round = logged.round
            set.side = logged.side?.rawValue
            let (done, planned) = (logged.numbers, logged.plannedNumbers)
            if done.target.isTime {
                (set.seconds, set.plannedSeconds) = (done.target.amount, planned.target.amount)
            } else {
                (set.reps, set.plannedReps) = (done.target.amount, planned.target.amount)
            }
            (set.weight, set.weightUnit) = (done.weight?.amount, done.weight?.unit.rawValue)
            set.plannedWeight = planned.weight?.amount
            set.plannedWeightUnit = planned.weight?.unit.rawValue
            set.loggedAt = logged.loggedAt
            set.clockWhenLogged = logged.clockWhenLogged
            set.restAdjustment = logged.restAdjustment
            set.timeAdded = logged.timeAdded
            set.restSkippedAt = logged.restSkippedAt
            context.insert(set)
            set.workoutSession = stored
        }
    }
}
