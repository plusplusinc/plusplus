import Foundation
import WorkoutStore

/// How long before a workout its reminder comes; off until chosen. Stored as its minutes.
public enum ReminderLead: Int, CaseIterable, Sendable {
    case off = 0
    case fiveMinutes = 5
    case tenMinutes = 10
}

/// A reminder of one coming workout, as the system is handed it.
public struct Reminder: Equatable, Sendable {
    /// The workout's day, "2026-11-24": a day has one reminder, so another for it takes its place.
    public let day: String
    /// When it comes, as the phone's clock and calendar read, with no time zone: with the app
    /// closed in another one, it still comes before 6:00 PM there.
    public let at: DateComponents
    public let title: String
    public let body: String

    /// The reminders of `upcoming`, each `lead` before its workout; none already past at `now`.
    ///
    /// Only the workout next is named. Those after it move with a miss, and the system shows a
    /// reminder as it was scheduled, so they say only that one is up.
    public static func reminders(
        of upcoming: [UpcomingWorkout],
        lead: ReminderLead,
        now: Date,
        calendar: Calendar,
        locale: Locale,
    ) -> [Self] {
        guard lead != .off else { return [] }
        return upcoming.compactMap { workout in
            let at = workout.startsAt.addingTimeInterval(-Double(lead.rawValue * 60))
            guard at > now else { return nil }
            let time = workout.timeText(locale: locale, calendar: calendar)
            return Self(
                day: workout.startsAt.formatted(
                    Date.ISO8601FormatStyle(timeZone: calendar.timeZone).year().month().day(),
                ),
                // In the person's own calendar, its era with it, which is how the system reads
                // components that name none: 2026 is a year long past in the Buddhist calendar.
                at: calendar.dateComponents([.era, .year, .month, .day, .hour, .minute], from: at),
                title: String(localized: "Workout at \(time)"),
                body: workout.isNext ? workout.name : String(localized: "A workout is up"),
            )
        }
    }
}
