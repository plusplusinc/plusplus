import Foundation

extension WeekPlan {
    /// The plan as Routine and the rows' day lines read it at a moment
    /// (`outlook(finishes:now:calendar:)`).
    public struct Outlook: Equatable, Sendable {
        /// The workouts as Routine lists them, top to bottom.
        public let rows: [Workout.ID]
        /// The workout next; nil with no workout in the order.
        public let upNext: UpNext?
        /// Each workout in the schedule, by the first day it comes up on.
        public let days: [Workout.ID: Date]
        /// The workouts finished today, in the order they finished.
        public let doneToday: [Workout.ID]

        public init(
            rows: [Workout.ID],
            upNext: UpNext? = nil,
            days: [Workout.ID: Date] = [:],
            doneToday: [Workout.ID] = [],
        ) {
            self.rows = rows
            self.upNext = upNext
            self.days = days
            self.doneToday = doneToday
        }
    }

    /// What Routine and the rows' day lines read of the plan at `now`, worked out together from
    /// one count of the finishes and one run of the schedule: the rows
    /// (`rows(finishes:now:calendar:)`), the one up (`upNext(finishes:now:calendar:)`), the
    /// first day each comes up in the schedule (`schedule(finishes:now:calendar:count:)`, the
    /// reach's count of days), and the workouts finished on `now`'s day, in the order or not
    /// (`finished(on:finishes:calendar:)`).
    public func outlook(finishes: [WorkoutFinish], now: Date, calendar: Calendar) -> Outlook {
        let counted = counted(finishes)
        // At most one a day, so the reach's count of days fills the schedule.
        let coming = coming(after: counted, count: Self.scheduleReach)
        let up = upNext(counted: counted, next: coming.first, now: now, calendar: calendar)
        let queued = withinReach(
            queue(up: up, coming: coming, now: now, calendar: calendar),
            now: now,
            calendar: calendar,
        )
        var days: [Workout.ID: Date] = [:]
        for day in queued where days[day.workoutID] == nil {
            days[day.workoutID] = day.day
        }
        return Outlook(
            rows: rows(counted: counted, coming: coming, now: now, calendar: calendar),
            upNext: up,
            days: days,
            doneToday: Self.finished(on: now, finishes: finishes, calendar: calendar),
        )
    }
}
