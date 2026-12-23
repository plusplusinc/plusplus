import Foundation

/// An exercise done in two or more workouts in the period: its top set in the oldest of them and
/// in the newest, and the change between.
public struct DiffItem: Identifiable, Equatable, Sendable {
    public let id: String
    /// As the newest workout logged it.
    public let name: String
    /// As it is now, for its load; nil for one since deleted.
    public let exercise: Exercise?
    public let isPerSide: Bool
    public let first: TopSet
    public let latest: TopSet
    public let change: Change
    let lastDone: Date
}

extension WorkoutLog {
    /// Every exercise in two or more workouts in the period around `now`. Gains first, then the
    /// rest; inside each, the most recently done first, a tie A to Z.
    public func diff(in list: ExerciseList, now: Date, calendar: Calendar) -> [DiffItem] {
        history(of: inPeriod(now: now, calendar: calendar), in: list)
            .compactMap { times in
                guard times.count >= 2, let newest = times.first, let oldest = times.last else {
                    return nil
                }
                let (first, latest) = (oldest.exercise.topSet, newest.exercise.topSet)
                return DiffItem(
                    id: newest.exercise.id,
                    name: newest.exercise.name,
                    exercise: newest.exercise.exercise,
                    isPerSide: newest.exercise.isPerSide,
                    first: first,
                    latest: latest,
                    change: latest.change(from: first),
                    lastDone: newest.endedAt,
                )
            }
            .sorted { one, other in
                if one.change.isUp != other.change.isUp {
                    return one.change.isUp
                }
                if one.lastDone != other.lastDone {
                    return one.lastDone > other.lastDone
                }
                return one.name.localizedStandardCompare(other.name) == .orderedAscending
            }
    }
}
