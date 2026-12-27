#if DEBUG
import Foundation
import WorkoutStore

/// What the screen after a workout needs to show itself whole on the simulator, which has no
/// Watch and no time to wait: used with `-seedLiveWorkout`.
extension LaunchOptions {
    /// `-seedMinutes <n>`: the seeded workout started this long ago, its sets logged evenly
    /// since. Without it, just now.
    static var seededMinutes: Int {
        UserDefaults.standard.integer(forKey: "seedMinutes")
    }

    /// `-seedHeartRate YES`: a workout has a heart rate, as if from the Watch: up through each set
    /// and down after it. A finished one's shows on its page, and a running one's in its graph,
    /// which `-heartRate` puts the button for in the bar.
    static var seedsHeartRate: Bool {
        UserDefaults.standard.bool(forKey: "seedHeartRate")
    }

    /// `-seedOffPlan YES`: the first row's sets were done at two steps more weight, or with no
    /// weight, of its target, and the second's after its first at a step less of its target each
    /// set. Nil for a set done as planned.
    static func offPlan(
        _ set: PlannedSet,
        of row: WorkoutExercise,
        in workout: Workout,
    ) -> SetNumbers? {
        guard UserDefaults.standard.bool(forKey: "seedOffPlan"),
              let index = workout.exercises.firstIndex(where: { $0.id == row.id }), index < 2
        else { return nil }
        var changed = row.at(round: set.round)
        let part: PlanPart = index == 0 && row.plan.weight != nil ? .weight : .target
        for _ in 0 ..< (index == 0 ? 2 : set.round - 1) {
            // Constant at the set's own numbers, so a step moves them.
            changed.step(part, by: index == 0 ? .up : .down)
        }
        return changed.plannedNumbers(round: set.round)
    }

    static func heartRates(of workoutSession: WorkoutSession) -> [HeartRate] {
        guard let end = workoutSession.endedAt else { return [] }
        if UserDefaults.standard.bool(forKey: "seedJagged") {
            return jaggedHeartRates(over: .init(start: workoutSession.startedAt, end: end))
        }
        let length = end.timeIntervalSince(workoutSession.startedAt)
        let logs = workoutSession.sets
            .map { $0.loggedAt.timeIntervalSince(workoutSession.startedAt) }
        return stride(from: 0, to: length, by: 5).map { second in
            // Each set lifts it from about 40 s before its log, and it falls for 80 s after.
            let lift = logs.map { log in
                let away = (second - log) / (second < log ? 40 : 80)
                return exp(-away * away)
            }.max() ?? 0
            let warm = 96 + 26 * min(second / 600, 1)
            return HeartRate(
                beatsPerMinute: warm + 36 * lift + 2 * sin(second / 11),
                at: workoutSession.startedAt.addingTimeInterval(second),
            )
        }
    }

    /// `-seedJagged YES`, with `-seedHeartRate YES`: a heart rate as uneven as a real one, made
    /// up: every one to nine seconds, jumping about, with two stretches missing. The same each
    /// time.
    nonisolated static func jaggedHeartRates(over window: DateInterval) -> [HeartRate] {
        var state: UInt64 = 7
        func random() -> Double {
            state = state &* 6_364_136_223_846_793_005 &+ 1_442_695_040_888_963_407
            return Double(state >> 33) / Double(UInt64(1) << 31)
        }
        var readings: [HeartRate] = []
        var second = 0.0
        var wander = 0.0
        while second < window.duration {
            let share = second / window.duration
            wander = wander * 0.8 + (random() - 0.5) * 14
            let isMissing = (0.3 ... 0.36).contains(share) || (0.71 ... 0.74).contains(share)
            if !isMissing {
                readings.append(HeartRate(
                    beatsPerMinute: 118 + 22 * sin(second / 47) + 10 * share + wander,
                    at: window.start.addingTimeInterval(second),
                ))
            }
            second += 1 + 8 * random()
        }
        return readings
    }
}
#endif
