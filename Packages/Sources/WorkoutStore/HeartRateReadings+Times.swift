import Foundation

/// The part of a finished workout's time that is one set's: the set, and the rest after it.
public struct HeartRateTime: Equatable, Sendable {
    public let name: String
    /// Its number in its exercise, from 1.
    public let set: Int
    /// Where it begins, from the workout's start, 0, to its end, 1. It ends where the next begins.
    public let start: Double
}

extension HeartRateReadings {
    /// Whose the workout's time is, first to last, from the sets of `exercises` as logged. A set
    /// begins as the rest before it is over: the one `workout` plans, with its +15 s taps or its
    /// skip, or with the row gone, the exercise's own. A timed set begins its time before its log.
    /// So a rest is the set's just done.
    public func times(of exercises: [LoggedExercise], in workout: Workout?) -> [HeartRateTime] {
        let done = exercises.flatMap { exercise in
            exercise.rounds.enumerated().flatMap { index, round in
                round.sides.map { (exercise: exercise, set: index + 1, logged: $0) }
            }
        }
        .sorted { $0.logged.loggedAt < $1.logged.loggedAt }
        var times: [HeartRateTime] = []
        for (index, one) in done.enumerated() {
            // A set's other side goes on with it.
            if let last = times.last, last.name == one.exercise.name, last.set == one.set {
                continue
            }
            let start = index == 0 ? 0 : begins(
                one.logged,
                after: done[index - 1].logged,
                of: done[index - 1].exercise,
                in: workout,
            )
            times.append(.init(name: one.exercise.name, set: one.set, start: start))
        }
        return times
    }

    private func begins(
        _ set: LoggedSet,
        after last: LoggedSet,
        of exercise: LoggedExercise,
        in workout: Workout?,
    ) -> Double {
        let (lastLog, log) = (place(of: last.loggedAt), place(of: set.loggedAt))
        let start = if case let .time(seconds) = set.numbers.target {
            log - Double(seconds) / length
        } else {
            lastLog + rest(after: last, of: exercise, before: set, in: workout) / length
        }
        return start.clamped(to: lastLog ... max(log, lastLog))
    }

    /// How long the rest after `set` ran, in seconds.
    private func rest(
        after set: LoggedSet,
        of exercise: LoggedExercise,
        before next: LoggedSet,
        in workout: Workout?,
    ) -> Double {
        if let skipped = set.restSkippedAt, let logged = set.clockWhenLogged {
            return max(skipped - logged, 0)
        }
        let isPlanned = workout?.exercises.contains { $0.id == set.row } == true
        let rest = isPlanned ? workout?.rest(after: set.planned, before: next.planned)
            : exercise.exercise?.defaultRest(for: set.numbers.target)
        return Double((rest ?? 0) + set.restAdjustment)
    }
}
