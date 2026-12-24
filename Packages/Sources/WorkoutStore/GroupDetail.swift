import Foundation

/// How a muscle group has been going, as its own screen shows: its sets, by week too, and when it
/// was last trained.
public struct GroupDetail: Equatable, Sendable {
    public let recency: GroupRecency
    /// The period's weeks, oldest first.
    public let weeks: [GroupWeek]
}

/// A muscle group's sets in one calendar week of the period.
public struct GroupWeek: Equatable, Sendable {
    public let firstDay: Date
    public let isThisWeek: Bool
    public internal(set) var sets = 0
}

extension WorkoutLog {
    /// `group` at `now`. Its sets are Balance's, so the weeks add up to the count on its row.
    public func detail(
        of group: MuscleGroup,
        in list: ExerciseList,
        now: Date,
        calendar: Calendar,
    ) -> GroupDetail {
        let period = period(now: now, calendar: calendar)
        var weeks = period.weeks.compactMap { days in
            days.first.map { first in
                GroupWeek(firstDay: first.date, isThisWeek: days.contains(where: \.isToday))
            }
        }
        for workoutSession in inPeriod(now: now, calendar: calendar) {
            guard let week = weeks.lastIndex(where: {
                $0.firstDay <= workoutSession.startedAt
            }) else { continue }
            weeks[week].sets += workoutSession.loggedExercises(in: list).sets(for: group)
        }
        return GroupDetail(
            recency: recency(
                of: group,
                sets: weeks.reduce(0) { $0 + $1.sets },
                in: list,
                now: now,
                calendar: calendar,
            ),
            weeks: weeks,
        )
    }
}
