import Foundation

/// The workout next in the routine's order (`Subroutine.upNext(finishes:now:calendar:)`).
public struct UpNext: Equatable, Sendable {
    public let workoutID: Workout.ID
    /// The start of the first day it is up; nil when no days are chosen.
    public let upFrom: Date?
    /// Whether it is up today: its first day has come.
    public let isUp: Bool

    /// What VoiceOver hears of it: "Up today", "Up next, since Tuesday", or, from a week back,
    /// "Up next, since Nov 17"; not up, as `coming(on:now:calendar:locale:)` reads its day,
    /// "Up Thursday". Nil with no days chosen.
    public func line(now: Date, calendar: Calendar, locale: Locale = .current) -> String? {
        guard let upFrom else { return nil }
        guard isUp else {
            return Self.coming(on: upFrom, now: now, calendar: calendar, locale: locale)
        }
        let today = calendar.startOfDay(for: now)
        if upFrom == today {
            return "Up today"
        }
        let days = calendar.dateComponents([.day], from: upFrom, to: today).day ?? 0
        let style = dateStyle(locale: locale, calendar: calendar)
        let since = upFrom.formatted(
            days < 7 ? style.weekday(.wide) : style.month(.abbreviated).day(),
        )
        return "Up next, since \(since)"
    }

    /// What VoiceOver hears of a day a workout comes up on, from today, as
    /// `dayWords(on:now:calendar:locale:)` shows it: "Up today", "Up Thursday", "Up next
    /// Wednesday", "Up Wednesday, Dec 16".
    public static func coming(
        on day: Date,
        now: Date,
        calendar: Calendar,
        locale: Locale = .current,
    ) -> String {
        let words = dayWords(on: day, now: now, calendar: calendar, locale: locale)
        switch Ahead(day, now: now, calendar: calendar) {
        case .today: return "Up today"
        case .nextWeek: return "Up next \(weekday(day, calendar: calendar, locale: locale))"
        case .thisWeek, .later: return "Up \(words)"
        }
    }

    /// The day alone, as a row's last line shows it: "Today"; one to six days ahead, the
    /// weekday, "Tuesday"; a week or more ahead but in the calendar's next week, "Next
    /// Wednesday"; past that, weekday, month, and day, "Wednesday, Dec 16". A week starting on
    /// Monday ends next week a day later than one starting on Sunday.
    public static func dayWords(
        on day: Date,
        now: Date,
        calendar: Calendar,
        locale: Locale = .current,
    ) -> String {
        switch Ahead(day, now: now, calendar: calendar) {
        case .today: "Today"
        case .thisWeek: weekday(day, calendar: calendar, locale: locale)
        case .nextWeek: "Next \(weekday(day, calendar: calendar, locale: locale))"
        case .later: day.formatted(
                dateStyle(locale: locale, calendar: calendar)
                    .weekday(.wide).month(.abbreviated).day(),
            )
        }
    }

    /// How long until a later day than today: "Tomorrow", "In 2 days", "In 9 days", or within a
    /// sentence "tomorrow", "in 2 days". Nil for today and before.
    public static func daysAhead(
        to day: Date,
        now: Date,
        calendar: Calendar,
        locale: Locale = .current,
        inSentence: Bool = false,
    ) -> String? {
        let today = calendar.startOfDay(for: now)
        let start = calendar.startOfDay(for: day)
        guard start > today else { return nil }
        var style = Date.AnchoredRelativeFormatStyle(
            anchor: start,
            allowedFields: [.day],
            presentation: .named,
            unitsStyle: .wide,
            locale: locale,
            calendar: calendar,
        )
        style.capitalizationContext = inSentence ? .middleOfSentence : .beginningOfSentence
        return style.format(today)
    }

    /// How far ahead a day is, as its words say it.
    private enum Ahead {
        /// Today, or a day before it.
        case today
        /// One to six days ahead.
        case thisWeek
        /// Seven or more days ahead, within the calendar's week after this one.
        case nextWeek
        /// After the calendar's next week.
        case later

        init(_ day: Date, now: Date, calendar: Calendar) {
            let today = calendar.startOfDay(for: now)
            let start = calendar.startOfDay(for: day)
            let days = calendar.dateComponents([.day], from: today, to: start).day ?? 0
            if days <= 0 {
                self = .today
            } else if days < 7 {
                self = .thisWeek
            } else if let week = calendar.dateInterval(of: .weekOfYear, for: today),
                      let nextWeek = calendar.dateInterval(of: .weekOfYear, for: week.end),
                      start < nextWeek.end
            {
                self = .nextWeek
            } else {
                self = .later
            }
        }
    }

    private static func weekday(_ day: Date, calendar: Calendar, locale: Locale) -> String {
        day.formatted(dateStyle(locale: locale, calendar: calendar).weekday(.wide))
    }
}
