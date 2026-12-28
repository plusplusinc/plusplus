import Foundation

/// The part of a finished workout's time that a set took, without the rest around it.
public struct HeartRateSpan: Equatable, Sendable {
    /// The set, whole, as its exercise's own list has it (`ReviewedSet.id`).
    public let set: PlannedSet
    public let exercise: Exercise.ID
    /// Where it begins and ends, from the workout's start, 0, to its end, 1.
    public let start: Double
    public internal(set) var end: Double
}

extension HeartRateReadings {
    /// When each set of `exercises` was done, first to last, never one over another. A set ends at
    /// its log and begins as the rest before it was over: the one `workout` plans, with its +15 s
    /// taps or its skip, or with the row gone, the exercise's own; the first, as the workout
    /// did. Where that rest can't have fit, as one made longer since, the set takes the later half
    /// of the time there was, so none is lost. A timed set begins its own time before its log. A
    /// set's other side goes on with it, unless another set came between them.
    public func spans(of exercises: [LoggedExercise], in workout: Workout?) -> [HeartRateSpan] {
        let done = exercises.flatMap { exercise in
            exercise.rounds.flatMap { round in
                round.sides.map { (exercise: exercise, logged: $0) }
            }
        }
        .sorted { $0.logged.loggedAt < $1.logged.loggedAt }
        var spans: [HeartRateSpan] = []
        for (index, one) in done.enumerated() {
            let set = one.logged.planned.wholeSet
            let end = place(of: one.logged.loggedAt)
            if let last = spans.last, last.set == set, last.exercise == one.exercise.id {
                spans[spans.count - 1].end = max(end, last.end)
                continue
            }
            let last = index == 0 ? nil : done[index - 1]
            let floor = last.map { place(of: $0.logged.loggedAt) } ?? 0
            let start = if case let .time(seconds) = one.logged.numbers.target {
                end - Double(seconds) / length
            } else if let last {
                begin(
                    after: floor,
                    resting: rest(
                        after: last.logged,
                        of: last.exercise,
                        before: one.logged,
                        in: workout,
                    ) / length,
                    by: end,
                )
            } else {
                floor
            }
            spans.append(HeartRateSpan(
                set: set,
                exercise: one.exercise.id,
                start: start.clamped(to: floor ... max(end, floor)),
                end: max(end, floor),
            ))
        }
        return spans
    }

    /// Where a set logged at `end` began, after a rest of `rest` from the log at `last`.
    private func begin(after last: Double, resting rest: Double, by end: Double) -> Double {
        last + rest < end ? last + rest : (last + end) / 2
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
