import Foundation
import WorkoutRules

/// How long before a workout its reminder comes, in whole minutes; at 0, as it starts.
public struct ReminderLead: Equatable, Sendable {
    public static let range = 0 ... 60
    /// Until one is chosen.
    public static let initial = Self(minutes: 10)
    private static let step = 5

    public let minutes: Int

    /// Held to the range.
    public init(minutes: Int) {
        self.minutes = min(max(minutes, Self.range.lowerBound), Self.range.upperBound)
    }

    /// Moved to the next 5 minutes that way, so 37 goes to 40 or 35; nil at the end it moves
    /// toward.
    public func stepped(by direction: StepDirection) -> Self? {
        let mark = minutes.nextMark(of: Self.step, by: direction)
        return minutes.stepped(delta: mark - minutes, within: Self.range).map(Self.init)
    }
}

/// A reminder of one coming workout, as the system is handed it.
public struct Reminder: Equatable, Sendable {
    /// The workout's day, "2026-11-24".
    public let day: String
    /// Whose workout it is, which its tap opens.
    public let subroutineID: Subroutine.ID
    /// When it comes, as the phone's clock and calendar read, with no time zone: with the app
    /// closed in another one, it still comes before 6:00 PM there.
    public let at: DateComponents
    public let title: String
    public let body: String

    /// The reminders of `upcoming`, each `lead` before its workout; none already past at `now`.
    ///
    /// Only each subroutine's next workout is named. Those after it move with a miss, and the
    /// system shows a reminder as it was scheduled, so they say only that one is up, and with
    /// several subroutines, whose: two at the same time would read alike.
    public static func reminders(
        of upcoming: [UpcomingWorkout],
        lead: ReminderLead,
        now: Date,
        calendar: Calendar,
        locale: Locale,
    ) -> [Self] {
        upcoming.compactMap { workout in
            let at = workout.startsAt.addingTimeInterval(-Double(lead.minutes * 60))
            guard at > now else { return nil }
            let time = workout.timeText(locale: locale, calendar: calendar)
            return Self(
                day: workout.startsAt.formatted(
                    Date.ISO8601FormatStyle(timeZone: calendar.timeZone).year().month().day(),
                ),
                subroutineID: workout.subroutineID,
                // In the person's own calendar, its era with it, which is how the system reads
                // components that name none: 2026 is a year long past in the Buddhist calendar.
                at: calendar.dateComponents([.era, .year, .month, .day, .hour, .minute], from: at),
                title: String(localized: "Workout at \(time)"),
                body: body(of: workout),
            )
        }
    }

    private static func body(of workout: UpcomingWorkout) -> String {
        if workout.isNext {
            workout.name
        } else if let subroutine = workout.subroutineName {
            String(localized: "\(subroutine): a workout is up")
        } else {
            String(localized: "A workout is up")
        }
    }

    static let prefix = "workout-reminder."

    /// What the system knows it by: its day and its subroutine, never its time. So one whose time
    /// changed takes the place of the one before, and two at the same time both come.
    var identifier: String {
        "\(Self.prefix)\(day).\(subroutineID)"
    }
}

extension [Reminder] {
    /// Of the identifiers `pending` in the system, the reminders that aren't among these: they go
    /// as these are scheduled. So do those of a build from before subroutines, named by the day
    /// alone, or each would come beside its replacement.
    func stale(among pending: [String]) -> [String] {
        let kept = Set(map(\.identifier))
        return pending.filter { $0.hasPrefix(Reminder.prefix) && !kept.contains($0) }
    }
}
