#if DEBUG
import Foundation

/// The workouts the fixtures run, and the rows they are built from.
extension WatchFixture {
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

    /// A light weight on a name that takes two lines, then a dumbbell in each hand.
    static let shoulderWorkout = Workout(name: "Shoulders", exercises: [
        row("push-up", sets: 1, .reps(12), nil, rest: 60),
        createdRow(
            "Chest-supported dumbbell lateral raise",
            sets: 3,
            .reps(10),
            pounds: 2.5,
            rest: 60,
        ),
        createdRow("Dumbbell squat", sets: 3, .reps(10), pounds: 30, rest: 60),
    ])

    /// A created exercise with a long name, done a side at a time.
    static func singleArmRow(sets: Int, rest: Int) -> WorkoutExercise {
        createdRow(
            "Single-arm dumbbell bench press",
            sets: sets,
            .reps(8),
            pounds: 30,
            rest: rest,
            isPerSide: true,
        )
    }

    /// A created exercise with dumbbells: one in each hand, or, a side at a time, one.
    private static func createdRow(
        _ name: String,
        sets: Int,
        _ target: SetTarget,
        pounds: Double,
        rest: Int,
        isPerSide: Bool = false,
    ) -> WorkoutExercise {
        WorkoutExercise(
            exercise: Exercise(created: CreatedExercise(
                id: "created:" + name.lowercased().replacing(" ", with: "-"),
                name: name,
                muscleGroups: [.chest],
                equipment: [.dumbbells],
                isPerSide: isPerSide,
                createdAt: start,
            )),
            plan: ExercisePlan(
                sets: sets,
                target: target,
                weight: Weight(pounds, .pounds),
                rest: .byHand(seconds: rest),
            ),
        )
    }

    static func supersetRows(sets: Int) -> [WorkoutExercise] {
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

    static func row(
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
}
#endif
