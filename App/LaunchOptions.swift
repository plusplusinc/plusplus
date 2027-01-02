#if DEBUG
import Foundation
import WorkoutStore

/// Launch arguments the UI tests pass, as `-name YES` or `-name value`. Compiled out of release
/// builds.
enum LaunchOptions {
    /// Start from an empty store.
    static var resetsStore: Bool {
        UserDefaults.standard.bool(forKey: "resetStore")
    }

    /// Name workouts from their muscle groups alone. A workout's style follows its id, so a test
    /// can't predict the standard name of a workout it just made; the muscle-group names are the
    /// same for every workout.
    static var usesFallbackNames: Bool {
        UserDefaults.standard.bool(forKey: "fallbackNames")
    }

    /// Run UIKit's animations, such as the keyboard rising and a sheet sliding up, without
    /// motion. XCTest waits after every action until it has seen each UIKit animation it saw
    /// start also stop. On a keyboard rise or a sheet, UIKit sometimes reports one animation's
    /// start twice and its stop once, and every later wait in that launch then runs out its 60 s.
    /// With no UIKit animations there is nothing to miscount. SwiftUI's own animations still run.
    static var turnsOffUIKitAnimations: Bool {
        UserDefaults.standard.bool(forKey: "noUIKitAnimations")
    }

    /// Draw the app's SwiftUI views as Reduce Motion has them, whatever the device's setting:
    /// XCTest has no way to turn the setting on. UIKit and the widget still follow the device.
    /// Read once, since the root's environment reads it on every update.
    static let reducesMotion = UserDefaults.standard.bool(forKey: "reduceMotion")

    /// `-seedRest <seconds>`: every rest after a set lasts this long, in place of the workout's,
    /// so the UI tests, launched with 0, log on with no rest between exercises. Read once, at
    /// launch, into `LiveWorkout.overrideRests(with:)`.
    static var restOverride: Int? {
        UserDefaults.standard.object(forKey: "seedRest").flatMap { _ in
            UserDefaults.standard.integer(forKey: "seedRest")
        }
    }

    /// `-heartRate <bpm>`: a workout's bar shows this heart rate, always fresh, as a simulator
    /// has no Watch reading one. For one that comes and changes, `-heartRateFeed`.
    static var heartRate: HeartRate? {
        UserDefaults.standard.object(forKey: "heartRate").flatMap { _ in
            HeartRate(
                beatsPerMinute: UserDefaults.standard.double(forKey: "heartRate"),
                at: .distantFuture,
            )
        }
    }

    /// With `resetsStore`, a workout to launch into in place of a new one: `-seedExercises`
    /// lists built-in exercise ids, comma-separated, and `-seedName` names it. A test that needs
    /// rows but doesn't check adding them starts with them, rather than spending seconds an add
    /// in the picker.
    /// `-seedSuperset` joins the seeded rows from one index to another, from 0, into a
    /// superset ("1,2"), for a workout to step through one; "1,2|3,4" joins two.
    /// `-seedSections` splits them into sections, each a count of rows and a name, in order
    /// ("2:Warm-up|3:|0:Finisher": a named one, an unnamed one, and an empty one); rows left
    /// over go in the last.
    /// `-seedSets` gives every seeded row that many sets, for a test that needs fewer logs to
    /// reach a workout's end. `-seedLiveWorkout <n>` also starts the seeded workout, with its
    /// first `n` sets logged as taps would, so the app opens mid-workout through the relaunch
    /// path, on the next set: none of them starts a rest.
    static var seededWorkout: SeededWorkout? {
        let defaults = UserDefaults.standard
        guard let ids = defaults.string(forKey: "seedExercises") else { return nil }
        return SeededWorkout(
            name: defaults.string(forKey: "seedName") ?? "",
            exercises: ids.split(separator: ",").compactMap { Exercise.builtIn(id: String($0)) },
            supersets: defaults.string(forKey: "seedSuperset")?.split(separator: "|")
                .compactMap { entry in
                    let ends = entry.split(separator: ",").compactMap { Int($0) }
                    return ends.count == 2 && ends[0] < ends[1] ? ends[0] ... ends[1] : nil
                } ?? [],
            sections: defaults.string(forKey: "seedSections")?.split(separator: "|").map { entry in
                let parts = entry.split(
                    separator: ":",
                    maxSplits: 1,
                    omittingEmptySubsequences: false,
                )
                return (Int(parts[0]) ?? 0, parts.count > 1 ? String(parts[1]) : "")
            } ?? [],
            // At least a set per row, and no fewer than none logged.
            sets: defaults.string(forKey: "seedSets").flatMap { Int($0) }.map { max($0, 1) },
            loggedSets: defaults.string(forKey: "seedLiveWorkout").flatMap { Int($0) }
                .map { max($0, 0) },
            time: defaults.string(forKey: "seedTime").flatMap { Int($0) }.map { max($0, 1) },
            varies: defaults.bool(forKey: "seedVaried"),
        )
    }

    /// Empties the store, then saves the workout and the workout session the launch arguments ask
    /// for.
    static func resetStore(
        _ store: Store,
        weightUnit: WeightUnit,
        namer: WorkoutNamer,
    ) async throws {
        try await store.deleteAll()
        let seed = seededWorkout
        let workout = seed?.workout(weightUnit: weightUnit)
        if seedsLog {
            try await seedLog(store, of: workout)
        }
        if seedsWorkouts {
            try await seedWorkouts(store, weightUnit: weightUnit)
        }
        if seedsRoutine {
            try await seedRoutine(store, weightUnit: weightUnit)
        }
        guard let seed, let workout else { return }
        try await store.save(workout)
        guard let logged = seed.loggedSets else { return }
        // `-seedAgo <seconds>`: its last set logged that long ago, as one left open.
        let last = Date.now.addingTimeInterval(-UserDefaults.standard.double(forKey: "seedAgo"))
        var workoutSession = WorkoutSession(
            workoutID: workout.id,
            workoutName: namer.shownName(of: workout) ?? "",
            startedAt: last.addingTimeInterval(-Double(seededMinutes * 60)),
        )
        let sets = Array(workout.setOrder.prefix(logged))
        for (index, set) in sets.enumerated() {
            guard let row = workout.exercises.first(where: { $0.id == set.row }) else { continue }
            // Evenly through the time so far, the last one at its end.
            let left = 1 - Double(index + 1) / Double(sets.count)
            workoutSession = workoutSession.logging(
                set,
                of: row,
                done: offPlan(set, of: row, in: workout),
                at: last.addingTimeInterval(-Double(seededMinutes * 60) * left),
            )
        }
        // Logged with no time kept, as before a rest's was: the workout opens on its next set,
        // not in the rest after the last one seeded.
        for index in workoutSession.sets.indices {
            workoutSession.sets[index].clockWhenLogged = nil
        }
        try await store.save(workoutSession)
    }
}

/// The workout, and the workout session on it, that `-seedExercises`, `-seedName`,
/// `-seedSuperset`, `-seedSets`, `-seedVaried`, and `-seedLiveWorkout` ask for.
struct SeededWorkout {
    let name: String
    let exercises: [Exercise]
    /// The rows joined into each superset, by index from 0.
    let supersets: [ClosedRange<Int>]
    /// How many of the rows each section takes, in order, and its name.
    let sections: [(count: Int, name: String)]
    /// Every row's sets, in place of its exercise's default.
    let sets: Int?
    /// With a workout in progress, how many of its sets are logged.
    let loggedSets: Int?
    /// `-seedTime <seconds>`: every timed row's time. Few, and a timed set runs out while a test
    /// waits; many, and a long time shows where it might not fit.
    let time: Int?
    /// `-seedVaried YES`: every row's reps or time, and its weight, Variable, each set stepped
    /// away from the row's own number, reps down and time and weight up: 10 reps at 35 lb over
    /// three sets is 12, 10, 8 at 30, 35, 40 lb.
    let varies: Bool

    /// `row` with each set at its own numbers.
    private static func varied(_ row: WorkoutExercise) -> WorkoutExercise {
        var row = row
        for part in [PlanPart.target, .weight] {
            row.setVariable(true, part)
            let isReps = part == .target && row.plan.target.measure == .reps
            for round in row.rounds {
                let steps = isReps ? (2 - round) * 2 : round - 2
                for _ in 0 ..< abs(steps) {
                    row.step(part, round: round, by: steps > 0 ? .up : .down)
                }
            }
        }
        return row
    }

    func workout(weightUnit: WeightUnit) -> Workout {
        var workout = Workout(
            name: name,
            exercises: exercises.map { exercise in
                var row = WorkoutExercise(exercise: exercise, weightUnit: weightUnit)
                if let sets {
                    row.plan.sets = sets
                }
                if let time, case .time = row.plan.target {
                    row.plan.target = .time(seconds: time)
                }
                return varies ? Self.varied(row) : row
            },
        )
        // First: a superset's rows added to a section one by one would come apart.
        split(&workout)
        for superset in supersets {
            for index in superset.dropLast() where workout.exercises.indices.contains(index + 1) {
                workout.join(workout.exercises[index].id, .below)
            }
        }
        return workout
    }

    /// Takes each section's rows off the front and adds them to it, the rest to the last.
    private func split(_ workout: inout Workout) {
        guard !sections.isEmpty else { return }
        var rows = workout.exercises[...]
        workout.exercises = []
        for (index, section) in sections.enumerated() {
            let made = WorkoutSection(name: section.name)
            workout.sections.append(made)
            let count = index == sections.count - 1 ? rows.count : max(section.count, 0)
            for row in rows.prefix(count) {
                workout.add(row, to: made.id)
            }
            rows = rows.dropFirst(count)
        }
    }
}
#endif
