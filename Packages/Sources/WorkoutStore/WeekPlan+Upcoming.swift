import Foundation

extension WeekPlan {
    /// The workouts coming in the `days` days from `now`'s, today's included, each at its day's
    /// time (`times`); a day with no time has none. `name` gives each workout's.
    ///
    /// They are the schedule's (`queue(finishes:now:calendar:count:)`): a missed workout is
    /// today's, and one done today leaves today empty. They follow only the day, not the hour, so
    /// today's stays once its time has passed, until it is done or the day is over.
    public func upcoming(
        finishes: [WorkoutFinish],
        now: Date,
        calendar: Calendar,
        days: Int = 14,
        name: (Workout.ID) -> String,
    ) -> [UpcomingWorkout] {
        guard hasTime,
              let end = calendar.date(
                  byAdding: .day,
                  value: days,
                  to: calendar.startOfDay(for: now),
              )
        else { return [] }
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
                    )
                }
            }
    }

    /// Whether any training day has a time.
    public var hasTime: Bool {
        trainingDays.contains { times.time(on: $0) != nil }
    }

    /// The time on `day`, which starts then; nil where it has none. A time the clocks skip that
    /// day is the first moment after the skip, and one they pass twice is the first.
    private func start(on day: Date, calendar: Calendar) -> Date? {
        times.time(on: calendar.component(.weekday, from: day)).flatMap { time in
            calendar.date(
                bySettingHour: time / 60,
                minute: time % 60,
                second: 0,
                of: day,
                matchingPolicy: .nextTime,
                repeatedTimePolicy: .first,
            )
        }
    }
}
