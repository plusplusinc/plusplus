import Foundation

extension ExerciseComment {
    /// When it was written, as read at `now`: for its exercise's newest, "Now" in its first minute;
    /// then its time that day, "3:42 PM", then its date, "Dec 24", with the year where that isn't
    /// this one, "Dec 24, 2025".
    public func whenText(
        at now: Date,
        isNewest: Bool,
        locale: Locale,
        calendar: Calendar = .current,
    ) -> String {
        // Either way: the clock can be a moment behind the comment (`adding(_:on:during:at:)`).
        if isNewest, abs(now.timeIntervalSince(writtenAt)) < Self.nowLength {
            return "Now"
        }
        let style = dateStyle(locale: locale, calendar: calendar)
        if calendar.isDate(writtenAt, inSameDayAs: now) {
            return writtenAt.formatted(style.hour().minute())
        }
        let date = style.month(.abbreviated).day()
        let isThisYear = calendar.isDate(writtenAt, equalTo: now, toGranularity: .year)
        return writtenAt.formatted(isThisYear ? date : date.year())
    }

    /// How long a comment reads "Now", in seconds.
    public static let nowLength: TimeInterval = 60
}
