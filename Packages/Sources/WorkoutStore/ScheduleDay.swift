import Foundation

/// A day as Routine's schedule names it, each part in the locale's own formats: "Wed" over
/// "Dec 2" on its row, and "Wednesday, December 2" as VoiceOver hears it.
public struct ScheduleDay: Equatable, Sendable {
    /// "Wed".
    public let weekday: String
    /// "Dec 2".
    public let monthDay: String
    /// "Wednesday, December 2".
    public let spoken: String

    public init(_ day: Date, calendar: Calendar, locale: Locale = .current) {
        func words(_ style: Date.FormatStyle) -> String {
            var style = style
            style.locale = locale
            style.calendar = calendar
            style.timeZone = calendar.timeZone
            return day.formatted(style)
        }
        weekday = words(.dateTime.weekday(.abbreviated))
        monthDay = words(.dateTime.month(.abbreviated).day())
        spoken = words(.dateTime.weekday(.wide).month(.wide).day())
    }
}

extension WorkoutLog {
    /// The `count` workout sessions finished last, oldest first, as Routine's schedule shows
    /// them above today.
    public func latest(_ count: Int) -> [WorkoutSession] {
        workoutSessions.prefix(count).reversed()
    }
}
