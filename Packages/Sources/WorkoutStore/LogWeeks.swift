import Foundation

/// The weeks of Log's calendar, each starting on the calendar's first weekday: from the week of
/// the first workout ever to this week, and never fewer than `leastCount`. The calendar shows a
/// few at a time, and the bar names the days they cover. A workout session belongs to the day it
/// started, in the calendar's time zone, as its row's date reads: one that runs past midnight
/// marks the day it began.
public struct LogWeeks: Equatable, Sendable {
    /// The weeks there are with nothing older logged, and that Log shows at once at most.
    public static let leastCount = 4

    /// One day of a week.
    public struct Day: Identifiable, Equatable, Sendable {
        /// The start of the day.
        public let date: Date
        /// A finished workout session started on it.
        public let hasWorkoutSession: Bool
        public let isToday: Bool
        /// After today, in this week's row: not drawn.
        public let isAfterToday: Bool

        public var id: Date {
            date
        }
    }

    /// The start of each week, oldest first, this week last.
    public let starts: [Date]
    let calendar: Calendar
    let today: Date
    private let workoutDays: Set<Date>

    /// The weeks up to `now`, with the days on which one of `workoutSessions` started.
    init(workoutSessions: [WorkoutSession], calendar: Calendar, now: Date) {
        self.calendar = calendar
        today = calendar.startOfDay(for: now)
        workoutDays = Set(workoutSessions.map { calendar.startOfDay(for: $0.startedAt) })
        let thisWeek = Self.week(of: now, in: calendar)
        let oldest = workoutDays.min() ?? thisWeek
        var starts = [thisWeek]
        while let last = starts.last, starts.count < Self.leastCount || last > oldest {
            // Counted from this week, so a clock change in between adds up to nothing.
            guard let start = calendar.date(
                byAdding: .weekOfYear,
                value: -starts.count,
                to: thisWeek,
            ) else { break }
            starts.append(calendar.startOfDay(for: start))
        }
        self.starts = starts.reversed()
    }

    private static func week(of date: Date, in calendar: Calendar) -> Date {
        calendar.dateInterval(of: .weekOfYear, for: date)?.start ?? calendar.startOfDay(for: date)
    }

    /// The seven days of the week starting on `start`.
    public func days(from start: Date) -> [Day] {
        (0 ..< 7).compactMap { offset in
            calendar.date(byAdding: .day, value: offset, to: start).map { date in
                let day = calendar.startOfDay(for: date)
                return Day(
                    date: day,
                    hasWorkoutSession: workoutDays.contains(day),
                    isToday: day == today,
                    isAfterToday: day > today,
                )
            }
        }
    }

    /// The first of the `count` weeks to show for the workout sessions in view, of those listed,
    /// newest first: this week last while the newest is in view, else the weeks that hold the most
    /// of those in view, the latest such. Nil with none in view.
    public func first(
        showing inView: Set<WorkoutSession.ID>,
        of listed: [WorkoutSession],
        count: Int,
    ) -> Date? {
        let latest = max(starts.count - count, 0)
        if let newest = listed.first, inView.contains(newest.id) {
            return starts[latest]
        }
        let weeks = listed.filter { inView.contains($0.id) }
            .compactMap { starts.firstIndex(of: Self.week(of: $0.startedAt, in: calendar)) }
        // Weeks that end on one of theirs, or start the calendar, are enough to try.
        let candidates = Set(weeks.map { min(max($0 - count + 1, 0), latest) })
        let best = candidates.max { one, other in
            let held = [one, other].map { first in
                weeks.count { (first ..< first + count).contains($0) }
            }
            return held[0] != held[1] ? held[0] < held[1] : one < other
        }
        return best.map { starts[$0] }
    }

    /// The first and last day of `count` weeks from the one starting on `start`, today at the
    /// latest; this week last where `start` is nil or no longer a week here.
    func days(from start: Date?, count: Int) -> (first: Date, last: Date) {
        let latest = max(starts.count - count, 0)
        let index = min(start.flatMap(starts.firstIndex(of:)) ?? latest, latest)
        let lastWeek = starts[min(index + count, starts.count) - 1]
        let last = calendar.date(byAdding: .day, value: 6, to: lastWeek) ?? today
        return (starts[index], min(calendar.startOfDay(for: last), today))
    }

    /// The calendar's one-letter weekday names, its first weekday first: "S M T W T F S".
    public var weekdayInitials: [String] {
        let symbols = calendar.veryShortStandaloneWeekdaySymbols
        let start = calendar.firstWeekday - 1
        return Array(symbols[start...] + symbols[..<start])
    }
}
