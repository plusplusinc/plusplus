import Foundation

extension Subroutine {
    /// The workouts coming in the `days` days from `now`'s, today's included, each at its day's
    /// time (`times`). `minutes` and `name` give each workout's.
    ///
    /// They are the schedule's (`queue(finishes:now:calendar:count:)`): a missed workout is
    /// today's, and one done today leaves today empty. They follow only the day, not the hour, so
    /// today's stays once its time has passed, until it is done or the day is over.
    public func upcoming(
        finishes: [WorkoutFinish],
        now: Date,
        calendar: Calendar,
        days: Int = 14,
        minutes: (Workout.ID) -> Int,
        name: (Workout.ID) -> String,
    ) -> [UpcomingWorkout] {
        guard let end = calendar.date(
            byAdding: .day,
            value: days,
            to: calendar.startOfDay(for: now),
        ) else { return [] }
        // At most one a day, so `days` of them reach the end.
        return queue(finishes: finishes, now: now, calendar: calendar, count: days)
            .enumerated()
            .filter { $0.element.day < end }
            .compactMap { index, queued in
                start(on: queued.day, calendar: calendar).map {
                    UpcomingWorkout(
                        startsAt: $0,
                        workoutID: queued.workoutID,
                        isNext: index == 0,
                        name: name(queued.workoutID),
                        minutes: minutes(queued.workoutID),
                    )
                }
            }
    }

    /// The time on `day`, which starts then; nil only where the calendar finds no such moment. A
    /// time the clocks skip that day is the first moment after the skip, and one they pass twice
    /// is the first.
    private func start(on day: Date, calendar: Calendar) -> Date? {
        let time = times.time(on: calendar.component(.weekday, from: day))
        return calendar.date(
            bySettingHour: time / 60,
            minute: time % 60,
            second: 0,
            of: day,
            matchingPolicy: .nextTime,
            repeatedTimePolicy: .first,
        )
    }
}
