import Foundation
import Testing
import WorkoutStore
@testable import Reminders

@Suite("What a reminder says, and when")
struct ReminderTests {
    private nonisolated static let calendar: Calendar = {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "America/New_York") ?? .gmt
        return calendar
    }()

    /// Nov `day`, 2026, at `hour` and `minute`. Nonisolated, so a test's arguments can build it.
    private nonisolated static func nov(_ day: Int, _ hour: Int, _ minute: Int = 0) -> Date {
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
        _ minutes: Int,
        now: Date = nov(24, 9),
        calendar: Calendar = calendar,
        locale: String = "en_US",
    ) -> [Reminder] {
        Reminder.reminders(
            of: upcoming,
            lead: ReminderLead(minutes: minutes),
            now: now,
            calendar: calendar,
            locale: Locale(identifier: locale),
        )
    }

    @Test("Only the next workout is named, and each comes its lead before, for its own day")
    func words() {
        let reminders = Self.reminders(10)
        // The time's own space is a narrow no-break one.
        #expect(reminders.map { $0.title.replacing("\u{202F}", with: " ") }
            == ["Workout at 6:00 PM", "Workout at 12:05 AM"])
        #expect(reminders.map(\.body) == ["Pull", "A workout is up"])
        #expect(reminders.map(\.day) == ["2026-11-24", "2026-11-26"])
        #expect(reminders.map { Self.calendar.date(from: $0.at) }
            == [Self.nov(24, 17, 50), Self.nov(25, 23, 55)])
        // No zone, so it comes by the clock wherever the phone is.
        #expect(reminders.allSatisfy { $0.at.timeZone == nil })
    }

    @Test("Each comes the minutes chosen before its workout, and at 0 as it starts", arguments: [
        (0, nov(24, 18), nov(26, 0, 5)),
        (5, nov(24, 17, 55), nov(26, 0, 0)),
        (37, nov(24, 17, 23), nov(25, 23, 28)),
        (60, nov(24, 17), nov(25, 23, 5)),
    ])
    func leads(minutes: Int, first: Date, second: Date) {
        #expect(Self.reminders(minutes).map { Self.calendar.date(from: $0.at) } == [first, second])
    }

    @Test("A step goes to the next 5 minutes that way, and nowhere past 0 or 60")
    func steps() {
        let leads = [0, 1, 10, 37, 58, 60].map(ReminderLead.init)
        #expect(leads.map { $0.stepped(by: .down)?.minutes } == [nil, 0, 5, 35, 55, 55])
        #expect(leads.map { $0.stepped(by: .up)?.minutes } == [5, 5, 15, 40, 60, nil])
    }

    /// A reminder at 6:00 PM on Nov 24 for each subroutine, in order, of a workout with its name.
    private static func evening(_ names: KeyValuePairs<Subroutine.ID, String>) -> [Reminder] {
        Reminder.reminders(
            of: names.map { subroutine, name in
                UpcomingWorkout(
                    startsAt: nov(24, 18),
                    subroutineID: subroutine,
                    workoutID: UUID(),
                    isNext: true,
                    name: name,
                    minutes: 45,
                )
            },
            lead: ReminderLead(minutes: 10),
            now: nov(24, 9),
            calendar: calendar,
            locale: Locale(identifier: "en_US"),
        )
    }

    @Test("Two at the same time are two reminders, each naming its own workout")
    func sameTime() {
        let (lifting, running) = (UUID(), UUID())
        let both = Self.evening([lifting: "Pull", running: "Easy run"])
        #expect(both.map(\.body) == ["Pull", "Easy run"])
        #expect(both.map(\.subroutineID) == [lifting, running])
        #expect(both[0].at == both[1].at)
        #expect(both[0].identifier != both[1].identifier)
    }

    @Test("A new set takes away what isn't in it, and one from a build before, its day's too")
    func stale() {
        let (lifting, running) = (UUID(), UUID())
        let both = Self.evening([lifting: "Pull", running: "Easy run"])
        let pending = both.map(\.identifier)
            + ["workout-reminder.2026-11-24", "workout-reminder.2026-11-26", "another"]
        #expect(both.stale(among: pending)
            == ["workout-reminder.2026-11-24", "workout-reminder.2026-11-26"])
        #expect(Self.evening([lifting: "Legs"]).stale(among: pending)
            == [both[1].identifier] + pending.dropFirst(2).dropLast())
        #expect([Reminder]().stale(among: pending) == pending.dropLast())
    }

    @Test("The time reads as the person's clock does")
    func dayClock() {
        #expect(Self.reminders(5, locale: "en_GB").first?.title == "Workout at 18:00")
    }

    @Test("None is scheduled for a moment already here or past")
    func past() {
        #expect(Self.reminders(10, now: Self.nov(24, 17, 49)).count == 2)
        #expect(Self.reminders(10, now: Self.nov(24, 17, 50)).map(\.day)
            == ["2026-11-26"])
    }

    @Test("In a calendar with other years, it comes in that calendar's year")
    func otherCalendar() {
        var buddhist = Calendar(identifier: .buddhist)
        buddhist.timeZone = Self.calendar.timeZone
        let first = Self.reminders(10, calendar: buddhist).first
        #expect(first?.at.year == 2569)
        #expect(first?.day == "2026-11-24")
    }
}
