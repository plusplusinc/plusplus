import Foundation
@testable import WorkoutStore

/// Workouts to jump about in, and the clock they run on.
enum JumpFixture {
    static let start = Date(timeIntervalSinceReferenceDate: 1000)

    static func at(_ seconds: Double) -> Date {
        start.addingTimeInterval(seconds)
    }

    static func row(
        _ name: String,
        sets: Int = 2,
        rest: Int = 60,
        _ target: SetTarget? = nil,
    ) throws -> WorkoutExercise {
        var row = try WorkoutExercise.builtIn(name) { plan in
            plan.sets = sets
            if let target {
                plan.target = target
            }
        }
        row.setRest(rest)
        return row
    }

    /// Bench press, push-up, and a plank of 30 s, two sets each, resting 60 s.
    static func plain() throws -> LiveWorkout {
        try live(Workout(exercises: [
            row("Barbell bench press"), row("Push-up"), row("Plank", .time(seconds: 30)),
        ]))
    }

    /// Bench press, then push-up and pull-up in a superset resting 75 s, two rounds.
    static func superset() throws -> LiveWorkout {
        var workout = try Workout(exercises: [
            row("Barbell bench press"), row("Push-up"), row("Pull-up"),
        ])
        workout.join(workout.exercises[1].id, .below)
        workout.setRestAfterRound(75, of: workout.exercises[1].id)
        return live(workout)
    }

    /// A Bulgarian split squat, a side at a time, then push-ups, two sets each.
    static func sides() throws -> LiveWorkout {
        try live(Workout(exercises: [row("Bulgarian split squat"), row("Push-up")]))
    }

    static func live(_ workout: Workout) -> LiveWorkout {
        LiveWorkout(workout: workout, workoutSession: WorkoutSession(
            workoutID: workout.id,
            workoutName: "Test",
            startedAt: start,
        ))
    }
}

extension LiveWorkout {
    /// Each set up as text, "0.1" the first row's first and "0.1L" its left side, in the order
    /// logging each as it comes up does them.
    var order: [String] {
        var live = self
        var order: [String] = []
        while let set = live.currentSet, order.count < 50 {
            order.append(text(of: set))
            live = live.logged(at: 1000 + Double(order.count))
        }
        return order
    }

    var current: String? {
        currentSet.map(text(of:))
    }

    private func text(of set: PlannedSet) -> String {
        let row = workout.exercises.firstIndex { $0.id == set.row } ?? -1
        let side = set.side.map { $0 == .left ? "L" : "R" } ?? ""
        return "\(row).\(set.round)\(side)"
    }

    func did(_ action: LiveWorkoutAction, at seconds: Double) -> LiveWorkout {
        handling(.did(action), at: JumpFixture.at(seconds)) ?? self
    }

    /// The current set logged.
    func logged(at seconds: Double) -> LiveWorkout {
        currentSet.map { did(.log($0), at: seconds) } ?? self
    }

    /// The first `count` sets logged, each 100 s after the last.
    func logged(_ count: Int) -> LiveWorkout {
        (1 ... count).reduce(self) { $0.logged(at: Double($1) * 100) }
    }

    func jumped(_ row: Int, at seconds: Double) -> LiveWorkout {
        did(.jump(to: workout.exercises[row].id), at: seconds)
    }

    func unlogged(
        _ row: Int,
        _ round: Int,
        _ side: Side? = nil,
        at seconds: Double,
    ) -> LiveWorkout {
        did(.unlog(planned(row, round, side)), at: seconds)
    }

    func planned(_ row: Int, _ round: Int, _ side: Side? = nil) -> PlannedSet {
        PlannedSet(row: workout.exercises[row].id, round: round, side: side)
    }

    /// Whether a rest runs at `seconds`.
    func rests(at seconds: Double) -> Bool {
        if case .resting = situation(at: JumpFixture.at(seconds)) {
            true
        } else {
            false
        }
    }
}
