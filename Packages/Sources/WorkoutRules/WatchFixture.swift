#if DEBUG
import Foundation

/// Fixed workouts in progress, one per frame of the Watch's boards, for its screenshots
/// (`-watchState`) and `WatchFaceTests`. Each is reached through the rules a person's taps
/// run (`landingStart`, `beginningCount`, `logging`, `pausing`), so it is a state the app can
/// be in. Debug only.
public enum WatchFixture: String, CaseIterable, Sendable {
    case startIn
    case set
    case resting
    case allLogged
    case timed
    /// A set by distance: no count, a key to log it.
    case distance
    /// A ride held to a heart rate, ten minutes in; and one in the first of three sets.
    case ride
    case rideInSets
    case perSide
    /// A name too long for one line, on a set done a side at a time.
    case longName
    /// The same, resting after its first set.
    case longNameResting
    /// The same, paused through that rest.
    case longNamePausedRest
    /// Resting before it, after another exercise: its place, and its plan per side where both
    /// fit one line.
    case longNameNext
    /// Resting before the next exercise, after another: "next" over its name, its place and
    /// short plan under its bars.
    case next
    case superset
    /// Resting before the first exercise of a section, its name over the exercise's, and the
    /// start of a workout whose first has one.
    case sectionRest
    case sectionStart
    /// In the last section, its exercise swapped after a set: two rows under one name.
    case sectionSwap
    /// Resting between a superset's two rounds, the first done: the push-up comes next.
    case supersetRest
    /// The same, paused through that rest.
    case supersetRestPaused
    case paused
    /// Four sets into a longer workout, for the time and list pages.
    case chestDay
    /// End tapped, with sets logged.
    case endChoice
    /// Finished on the wrist.
    case finished
    /// Another app's workout took over the Watch's, with sets logged.
    case takenOver
    /// The Watch's workout session ended with no reason given, with sets logged.
    case stopped
    /// Wrist down through a rest.
    case dimmed

    /// The moment every fixture is read at, fixed so a screenshot is the same each time.
    public static let start = Date(timeIntervalSinceReferenceDate: 820_000_000)

    /// The workout as the fixture holds it, and the moment it is shown at.
    public var live: (live: LiveWorkout, at: Date) {
        switch self {
        case .startIn: Self.run(Self.benchWorkout, sets: 0, then: 0)
        case .set: Self.run(Self.benchWorkout, sets: 0, then: Self.lead)
        case .chestDay, .endChoice, .takenOver, .stopped: Self.run(
                Self.chestDayWorkout,
                sets: 4,
                then: 70,
            )
        case .finished: Self.run(Self.pushDayWorkout, sets: 9, then: 5)
        case .dimmed: Self.run(Self.benchWorkout, sets: 1, then: 32)
        case .resting: Self.run(Self.benchWorkout, sets: 1, then: 32)
        case .allLogged: Self.run(Self.pushDayWorkout, sets: 9, then: 1)
        case .timed: Self.run(Self.plankWorkout, sets: 0, then: Self.lead + 18)
        case .distance: Self.run(Self.runWorkout, sets: 1, then: 70)
        case .ride: Self.run(Self.rideWorkout(sets: 1), sets: 0, then: 600)
        case .rideInSets: Self.run(Self.rideWorkout(sets: 3), sets: 0, then: 600)
        case .perSide: Self.run(Self.rowWorkout, sets: 2, then: 70)
        case .longName: Self.run(Self.singleArmWorkout, sets: 2, then: 70)
        case .longNameResting: Self.run(Self.singleArmWorkout, sets: 2, then: 32)
        case .longNamePausedRest: Self.pausedInRest(Self.singleArmWorkout, sets: 2, then: 10)
        case .longNameNext: Self.run(Self.benchThenSingleArmWorkout, sets: 1, then: 32)
        case .next: Self.run(Self.pushDayWorkout, sets: 3, then: 10)
        case .sectionRest: Self.run(Self.sectionsWorkout, sets: 8, then: 1)
        case .sectionStart: Self.run(Self.sectionsWorkout, sets: 0, then: 0)
        case .sectionSwap: Self.swappedInSection
        case .superset: Self.run(Self.supersetWorkout, sets: 2, then: 40)
        case .supersetRest: Self.run(Self.supersetDemo, sets: 2, then: 14)
        case .supersetRestPaused: Self.pausedInRest(Self.supersetDemo, sets: 2, then: 14)
        case .paused: Self.pausedOnSecondSet
        }
    }

    /// A workout to run on the Watch alone, from Start: a set, a name too long for one line, a
    /// set done a side at a time, a timed set, and a superset.
    public static var demo: Workout {
        Workout(name: "Watch demo", exercises: [
            row("barbell-bench-press", sets: 2, .reps(5), Weight(45, .pounds), rest: 20),
            singleArmRow(sets: 1, rest: 15),
            row("dumbbell-row", sets: 2, .reps(10), Weight(25, .pounds), rest: 15),
            row("plank", sets: 1, .time(seconds: 20), nil, rest: 15),
        ] + supersetRows(sets: 2))
    }

    /// A superset of two rounds to run on the Watch alone, from Start: two logs reach the rest
    /// between its rounds, for a recording of that rest ending.
    public static var supersetDemo: Workout {
        Workout(name: "Superset demo", exercises: supersetRows(sets: 2))
    }

    /// Two named sections, run on the Watch alone from Start with no tap: each one's name comes
    /// up, the second's at the log a timed set's count ends in, for a recording of both.
    public static var sectionsDemo: Workout {
        var workout = Workout(name: "Sections demo", exercises: [
            row("plank", sets: 1, .time(seconds: 5), nil, rest: 15),
            row("barbell-bench-press", sets: 2, .reps(5), Weight(45, .pounds), rest: 15),
        ])
        workout.startSection(at: workout.exercises[1].id)
        workout.renameSection(workout.sections[0].id, to: "Warm up")
        workout.renameSection(workout.sections[1].id, to: "Cool down on the mat with the kids")
        return workout
    }

    private static var swappedInSection: (LiveWorkout, Date) {
        var (live, now) = run(sectionsWorkout, sets: 9, then: 1)
        let other = row("push-up", sets: 2, .reps(12), nil, rest: 60)
        live.workout.swap(live.workout.exercises[4].id, for: other, in: .builtIn)
        return (live, now)
    }

    // MARK: The workouts

    /// Three sections, the second unnamed and a superset.
    static let sectionsWorkout: Workout = {
        var workout = Workout(name: "Saturday in the garage before anyone is up", exercises: [
            row("push-up", sets: 2, .reps(12), nil, rest: 60),
            row("plank", sets: 2, .time(seconds: 30), nil, rest: 60),
        ] + supersetRows(sets: 2) + [
            row("barbell-bench-press", sets: 2, .reps(5), Weight(45, .pounds), rest: 60),
        ])
        workout.startSection(at: workout.exercises[2].id)
        workout.startSection(at: workout.exercises[4].id)
        workout.renameSection(workout.sections[0].id, to: "Warm up slowly, shoulders first")
        workout.renameSection(workout.sections[2].id, to: "Cool down on the mat with the kids")
        return workout
    }()

    static let benchWorkout = Workout(name: "Push day", exercises: [
        row("barbell-bench-press", sets: 3, .reps(5), Weight(45, .pounds), rest: 60),
    ])

    static let pushDayWorkout = Workout(name: "Push day", exercises: [
        row("barbell-bench-press", sets: 3, .reps(5), Weight(45, .pounds), rest: 60),
        row("push-up", sets: 3, .reps(12), nil, rest: 45),
        row("pull-up", sets: 3, .reps(6), nil, rest: 60),
    ])

    static let chestDayWorkout = Workout(name: "Chest day", exercises: [
        row("push-up", sets: 3, .reps(12), nil, rest: 45),
        row("barbell-bench-press", sets: 3, .reps(5), Weight(45, .pounds), rest: 60),
        row("dumbbell-row", sets: 3, .reps(10), Weight(25, .pounds), rest: 60),
        row("plank", sets: 3, .time(seconds: 60), nil, rest: 30),
        row("pull-up", sets: 3, .reps(8), nil, rest: 60),
    ])

    static let plankWorkout = Workout(name: "Core", exercises: [
        row("plank", sets: 3, .time(seconds: 60), nil, rest: 30),
    ])

    static let runWorkout = Workout(name: "Intervals", exercises: [
        row("running", sets: 4, .distance(Distance(1.5, .miles)), nil, rest: 60),
    ])

    /// A 30-minute ride held to 121 to 138, as the phone sends one.
    static func rideWorkout(sets: Int) -> Workout {
        var ride = row(
            "stationary-bike-ride",
            sets: sets,
            .time(seconds: 1800),
            nil,
            rest: 60,
        )
        ride.plan.heartRateTarget = .range(HeartRateRange(low: 121, high: 138))
        return Workout(name: "Easy ride", exercises: [ride])
    }

    static let rowWorkout = Workout(name: "Pull day", exercises: [
        row("dumbbell-row", sets: 3, .reps(10), Weight(25, .pounds), rest: 60),
    ])

    static let singleArmWorkout = Workout(name: "Push day", exercises: [
        singleArmRow(sets: 3, rest: 60),
    ])

    static let benchThenSingleArmWorkout = Workout(name: "Push day", exercises: [
        row("barbell-bench-press", sets: 1, .reps(5), Weight(45, .pounds), rest: 60),
        singleArmRow(sets: 3, rest: 60),
    ])

    static let supersetWorkout = Workout(name: "Upper body", exercises: supersetRows(sets: 3))

    /// A created exercise with a long name, done a side at a time.
    private static func singleArmRow(sets: Int, rest: Int) -> WorkoutExercise {
        WorkoutExercise(
            exercise: Exercise(created: CreatedExercise(
                id: "created:single-arm-dumbbell-bench-press",
                name: "Single-arm dumbbell bench press",
                muscleGroups: [.chest],
                equipment: [.dumbbells],
                isPerSide: true,
                createdAt: start,
            )),
            plan: ExercisePlan(
                sets: sets,
                target: .reps(8),
                weight: Weight(30, .pounds),
                rest: .byHand(seconds: rest),
            ),
        )
    }

    private static func supersetRows(sets: Int) -> [WorkoutExercise] {
        let group = UUID()
        return [
            WorkoutExercise(
                exercise: exercise("push-up"),
                plan: ExercisePlan(sets: sets, target: .reps(12), rest: .byHand(seconds: 0)),
                supersetID: group,
                roundRest: .byHand(seconds: 30),
            ),
            WorkoutExercise(
                exercise: exercise("pull-up"),
                plan: ExercisePlan(sets: sets, target: .reps(6), rest: .byHand(seconds: 0)),
                supersetID: group,
                roundRest: .byHand(seconds: 30),
            ),
        ]
    }

    private static func row(
        _ id: String,
        sets: Int,
        _ target: SetTarget,
        _ weight: Weight?,
        rest: Int,
    ) -> WorkoutExercise {
        WorkoutExercise(
            exercise: exercise(id),
            plan: ExercisePlan(
                sets: sets,
                target: target,
                weight: weight,
                rest: .byHand(seconds: rest),
            ),
        )
    }

    private static func exercise(_ id: String) -> Exercise {
        guard let exercise = Exercise.builtIn(id: id) else {
            preconditionFailure("No built-in exercise \(id)")
        }
        return exercise
    }

    // MARK: Running them

    /// From Start to its first set: "Start in" and its hold.
    static let lead = Double(LiveWorkout.startIn) + LiveWorkout.startInHold

    /// Starts `workout` at `start`, logs its first `sets` sets as a person would, each once its
    /// count and the rest before it are over, then waits `then` seconds after the last log (or
    /// after Start).
    static func run(_ workout: Workout, sets: Int, then: Double) -> (LiveWorkout, Date) {
        var now = start
        var live = LiveWorkout(
            workout: workout,
            workoutSession: WorkoutSession(
                workoutID: workout.id,
                workoutName: workout.name,
                startedAt: now,
            ),
        )
        live.workoutSession = live.landingStart(at: now)
        for done in 0 ..< sets {
            if done > 0 {
                now = afterRest(live, from: now)
            }
            live.workoutSession = live.beginningCount(at: now)
            if let count = live.setCount {
                now = max(now, live.workoutSession.date(ofClock: count.startClock))
            }
            now += 3
            guard let set = live.currentSet, let item = live.currentExercise else { break }
            live.workoutSession = live.logging(set, of: item, at: now)
        }
        return (live, now + then)
    }

    /// Past the rest after the last log, if there is one, else `now`.
    private static func afterRest(_ live: LiveWorkout, from now: Date) -> Date {
        live.rest().map { live.workoutSession.date(ofClock: $0.leaveClock) + 0.5 } ?? now
    }

    /// Bench's second set, paused a few seconds in.
    private static var pausedOnSecondSet: (LiveWorkout, Date) {
        var (live, now) = run(benchWorkout, sets: 1, then: 0)
        now = afterRest(live, from: now)
        live.workoutSession = live.beginningCount(at: now)
        live.workoutSession = live.workoutSession.pausing(at: now + 8)
        return (live, now + 20)
    }

    /// `workout` with its first `sets` sets logged, paused `then` seconds into the rest after
    /// them, and read twenty seconds later.
    private static func pausedInRest(
        _ workout: Workout,
        sets: Int,
        then: Double,
    ) -> (LiveWorkout, Date) {
        var (live, now) = run(workout, sets: sets, then: then)
        live.workoutSession = live.workoutSession.pausing(at: now)
        return (live, now + 20)
    }
}
#endif
