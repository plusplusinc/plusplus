import Foundation
import Reminders
import Testing
import WorkoutStore

@Suite("What a reminder says, and when")
struct ReminderTests {
    private static let calendar: Calendar = {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "America/New_York") ?? .gmt
        return calendar
    }()

    /// Nov `day`, 2026, at `hour` and `minute`.
    private static func nov(_ day: Int, _ hour: Int, _ minute: Int = 0) -> Date {
        calendar.date(from: DateComponents(
            year: 2026,
            month: 11,
            day: day,
            hour: hour,
            minute: minute,
        )) ?? .now
    }

    private static let upcoming = [
        UpcomingWorkout(
            startsAt: nov(24, 18),
            workoutID: UUID(),
            isNext: true,
            name: "Pull",
            minutes: 45,
        ),
        UpcomingWorkout(
            startsAt: nov(26, 0, 5),
            workoutID: UUID(),
            isNext: false,
            name: "Legs",
            minutes: 45,
        ),
    ]

    private static func reminders(
        _ lead: ReminderLead,
        now: Date = nov(24, 9),
        calendar: Calendar = calendar,
        locale: String = "en_US",
    ) -> [Reminder] {
        Reminder.reminders(
            of: upcoming,
            lead: lead,
            now: now,
            calendar: calendar,
            locale: Locale(identifier: locale),
        )
    }

    @Test("Only the next workout is named, and each comes its lead before, for its own day")
    func words() {
        let reminders = Self.reminders(.tenMinutes)
        // The time's own space is a narrow no-break one.
        #expect(reminders.map { $0.title.replacing("\u{202F}", with: " ") }
            == ["Workout at 6:00 PM", "Workout at 12:05 AM"])
        #expect(reminders.map(\.body) == ["Pull", "A workout is up"])
        #expect(reminders.map(\.day) == ["2026-11-24", "2026-11-26"])
        #expect(reminders.map { Self.calendar.date(from: $0.at) }
            == [Self.nov(24, 17, 50), Self.nov(25, 23, 55)])
        // No zone, so it comes by the clock wherever the phone is.
        #expect(reminders.allSatisfy { $0.at.timeZone == nil })
        #expect(Self.reminders(.off).isEmpty)
    }

    @Test("The time reads as the person's clock does")
    func dayClock() {
        #expect(Self.reminders(.fiveMinutes, locale: "en_GB").first?.title == "Workout at 18:00")
    }

    @Test("None is scheduled for a moment already here or past")
    func past() {
        #expect(Self.reminders(.tenMinutes, now: Self.nov(24, 17, 49)).count == 2)
        #expect(Self.reminders(.tenMinutes, now: Self.nov(24, 17, 50)).map(\.day)
            == ["2026-11-26"])
    }

    @Test("In a calendar with other years, it comes in that calendar's year")
    func otherCalendar() {
        var buddhist = Calendar(identifier: .buddhist)
        buddhist.timeZone = Self.calendar.timeZone
        let first = Self.reminders(.tenMinutes, calendar: buddhist).first
        #expect(first?.at.year == 2569)
        #expect(first?.day == "2026-11-24")
    }
}
