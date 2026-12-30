#if DEBUG
import Foundation
import WorkoutStore

extension LaunchOptions {
    /// `-today 2026-11-25`: the app takes that day, at 9:00, as today for what the routine
    /// has up, at launch, on Routine, and under the workout's name, and for Log's calendar.
    static var today: Date? {
        UserDefaults.standard.string(forKey: "today").flatMap(day(_:)).map {
            $0.addingTimeInterval(9 * 3600)
        }
    }

    /// `-seedRoutine YES`, with `resetsStore`: the drawings' week, three workouts, Push, Pull, and
    /// Legs, edited a week before today, in that order on Monday, Tuesday, Thursday, Friday, and
    /// Saturday. `-seedRoutineDone Push@2026-11-23,Pull@2026-11-25` finishes each named workout
    /// at 18:00 on its day.
    static var seedsRoutine: Bool {
        UserDefaults.standard.bool(forKey: "seedRoutine")
    }

    /// `-seedRoutineLong YES`, with `-seedRoutine`: the three named as the maintainer's are, as
    /// long as names get, in place of Push, Pull, and Legs, which `-seedRoutineDone` still names
    /// them by, and each opening with his stretches (`warmUp`).
    private static var seedsLongNames: Bool {
        UserDefaults.standard.bool(forKey: "seedRoutineLong")
    }

    /// `-seedRoutineExtra 2`, with `-seedRoutine`: as many more workouts after the three, up to
    /// three, so the order runs past what Routine's card shows at once.
    private static var extraCount: Int {
        min(max(UserDefaults.standard.integer(forKey: "seedRoutineExtra"), 0), extraWorkouts.count)
    }

    /// `-seedRoutineTimes 1080`, with `-seedRoutine`: the time every workout starts, in minutes
    /// after midnight, else 6:00 AM; `-seedRoutineTimes 1080,3:420,7:540`, Tuesday's and Saturday's
    /// own too.
    private static var seededTimes: WorkoutTimes {
        let entries = (UserDefaults.standard.string(forKey: "seedRoutineTimes") ?? "")
            .split(separator: ",").map { $0.split(separator: ":").compactMap { Int($0) } }
        let days = entries.filter { $0.count == 2 }.map { ($0[0], $0[1]) }
        return WorkoutTimes(
            days.isEmpty ? .constant : .variable,
            usual: entries.first { $0.count == 1 }?.first ?? WorkoutTimes.start,
            byDay: Dictionary(days, uniquingKeysWith: { first, _ in first }),
        )
    }

    /// `-seedSubroutine morning`, with `-seedRoutine`: a second subroutine, runs at 7:00 AM on
    /// weekdays.
    private static var seedsMornings: Bool {
        UserDefaults.standard.string(forKey: "seedSubroutine") == "morning"
    }

    private static let runs = ["Easy run", "Intervals by the river", "Long run"]

    private static let extraWorkouts: [(String, [String])] = [
        ("Core and carries before work", ["plank", "farmers-carry", "dead-bug"]),
        ("Hotel room circuit", ["push-up", "bodyweight-squat", "glute-bridge"]),
        ("Sunday long walk and stretch", ["walking-lunge-alternating", "inchworm"]),
    ]

    private static let longNames = [
        "Push": "Don\u{2019}t feel like an old man yet",
        "Pull": "Throwing my kids up in the air",
        "Legs": "Foundation builder",
    ]

    static func seedRoutine(_ store: Store, weightUnit: WeightUnit) async throws {
        let edited = (today ?? .now).addingTimeInterval(-7 * 86400)
        var ids: [String: Workout.ID] = [:]
        var order: [Workout.ID] = []
        let long = seedsLongNames
        // The three, long-named and warmed up when asked, then the extras as they are.
        let seeded = routineWorkouts.map { name, rows in
            (name, long ? longNames[name] ?? name : name, long ? warmUp + rows : rows)
        } + extraWorkouts.prefix(extraCount).map { name, rows in (name, name, rows) }
        for (name, shown, rows) in seeded {
            let workout = Workout(name: shown, exercises: rows.compactMap { id in
                Exercise.builtIn(id: id)
                    .map { WorkoutExercise(exercise: $0, weightUnit: weightUnit) }
            })
            try await store.save(workout, at: edited)
            ids[name] = workout.id
            order.append(workout.id)
        }
        var subroutines = [
            Subroutine(trainingDays: [2, 3, 5, 6, 7], order: order, times: seededTimes),
        ]
        if seedsMornings {
            let runs = runs.map { name in
                Workout(
                    name: name,
                    exercises: Exercise.builtIn(id: "running")
                        .map { [WorkoutExercise(exercise: $0, weightUnit: weightUnit)] } ?? [],
                )
            }
            for run in runs {
                try await store.save(run, at: edited)
            }
            subroutines.append(Subroutine(
                trainingDays: Set(2 ... 6),
                order: runs.map(\.id),
                times: WorkoutTimes(usual: 7 * 60),
            ))
        }
        try await store.save(Routine(subroutines), at: edited)
        let done = UserDefaults.standard.string(forKey: "seedRoutineDone") ?? ""
        for entry in done.split(separator: ",") {
            let parts = entry.split(separator: "@").map(String.init)
            guard parts.count == 2, let id = ids[parts[0]],
                  let day = day(parts[1]) else { continue }
            let end = day.addingTimeInterval(18 * 3600)
            var finished = WorkoutSession(
                workoutID: id,
                workoutName: seedsLongNames ? longNames[parts[0]] ?? parts[0] : parts[0],
                startedAt: end.addingTimeInterval(-45 * 60),
            )
            finished.endedAt = end
            try await store.save(finished)
        }
    }

    private static let warmUp = ["forward-arm-circles", "backward-arm-circles", "inchworm"]

    private static let routineWorkouts: [(String, [String])] = [
        ("Push", ["barbell-bench-press", "overhead-press", "triceps-extension"]),
        ("Pull", ["barbell-row", "pull-up", "biceps-curl"]),
        ("Legs", ["barbell-back-squat", "romanian-deadlift", "walking-lunge-alternating"]),
    ]

    /// The start of a "2026-11-25" day in the phone's calendar.
    private static func day(_ text: String) -> Date? {
        let parts = text.split(separator: "-").compactMap { Int($0) }
        guard parts.count == 3 else { return nil }
        return Calendar.current.date(from: DateComponents(
            year: parts[0],
            month: parts[1],
            day: parts[2],
        ))
    }
}
#endif
