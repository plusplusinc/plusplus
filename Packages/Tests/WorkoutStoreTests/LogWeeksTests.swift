import Foundation
import Testing
@testable import WorkoutStore

@Suite("Log's weeks: from the first workout's week to this week, a day per square")
struct LogWeeksTests {
    private typealias Fixture = LogFixture

    private static let dash = "\u{2009}\u{2013}\u{2009}"

    private static func calendar(firstWeekday: Int) -> Calendar {
        var calendar = Fixture.calendar
        calendar.firstWeekday = firstWeekday
        calendar.locale = Fixture.locale
        return calendar
    }

    private static let sundayFirst = calendar(firstWeekday: 1)
    private static let mondayFirst = calendar(firstWeekday: 2)

    private func weeks(
        _ workoutSessions: [WorkoutSession] = [],
        calendar: Calendar = sundayFirst,
        now: Date = Fixture.now,
    ) -> LogWeeks {
        LogWeeks(workoutSessions: workoutSessions, calendar: calendar, now: now)
    }

    private func day(_ year: Int, _ month: Int, _ day: Int) -> Date {
        Fixture.calendar.date(from: DateComponents(year: year, month: month, day: day))
            ?? .distantPast
    }

    private func days(_ weeks: LogWeeks) -> [LogWeeks.Day] {
        weeks.starts.flatMap(weeks.days(from:))
    }

    private func range(_ weeks: LogWeeks, from start: Date? = nil) -> String {
        weeks.rangeText(from: start, count: 4, locale: Fixture.locale)
    }

    @Test("A week that starts on Sunday: Sun Oct 25 to Sat Nov 21, today the last square")
    func sundayWeeks() throws {
        let weeks = weeks()
        #expect(range(weeks) == "Oct 25\(Self.dash)Nov 21")
        #expect(weeks.spokenRange(from: nil, count: 4, locale: Fixture.locale)
            == "October 25 to November 21")
        #expect(weeks.starts.count == 4, "with nothing older, the four that show at once")
        #expect(days(weeks).count == 28)
        #expect(try #require(days(weeks).last).isToday)
        #expect(days(weeks).allSatisfy { !$0.isAfterToday })
        #expect(weeks.weekdayInitials == ["S", "M", "T", "W", "T", "F", "S"])
    }

    @Test("A week that starts on Monday: Mon Oct 26 to Sun Nov 22, Sunday after today")
    func mondayWeeks() throws {
        let weeks = weeks(calendar: Self.mondayFirst)
        #expect(range(weeks) == "Oct 26\(Self.dash)Nov 21")
        let lastWeek = try weeks.days(from: #require(weeks.starts.last))
        #expect(lastWeek.map(\.isToday) == [false, false, false, false, false, true, false])
        #expect(lastWeek.map(\.isAfterToday) == [false, false, false, false, false, false, true])
        #expect(weeks.weekdayInitials == ["M", "T", "W", "T", "F", "S", "S"])
    }

    @Test("The weeks go back to the first workout's, over a year and its clock changes")
    func backToTheFirst() {
        let weeks = weeks([
            Fixture.workoutSession(daysAgo: 2, []),
            Fixture.workoutSession(daysAgo: 400, []),
        ])
        #expect(weeks.starts.first == day(2025, 10, 12), "the week of Fri Oct 17, 2025")
        #expect(weeks.starts.count == 58)
        #expect(weeks.starts.allSatisfy {
            Self.sundayFirst.dateInterval(of: .weekOfYear, for: $0)?.start == $0
        })
        #expect(days(weeks).filter(\.hasWorkoutSession).map(\.date)
            == [day(2025, 10, 17), day(2026, 11, 19)])
    }

    @Test("A workout across midnight marks the day it started, the day its row reads")
    func acrossMidnight() {
        let late = WorkoutSession(
            workoutID: UUID(),
            workoutName: "Late",
            startedAt: Fixture.date(day: 19, hour: 23, minute: 30),
            endedAt: Fixture.date(day: 20, hour: 0, minute: 40),
        )
        #expect(days(weeks([late])).filter(\.hasWorkoutSession).map(\.date) == [day(2026, 11, 19)])
        #expect(late.logLine(locale: Fixture.locale, calendar: Fixture.calendar)
            .hasPrefix("Thu, Nov 19"))
    }

    @Test("Two workouts on one day mark one square and count two; one in progress counts none")
    func countsWorkoutSessions() {
        let inProgress = WorkoutSession(
            workoutID: UUID(),
            workoutName: "Now",
            startedAt: Fixture.now,
        )
        let log = WorkoutLog(workoutSessions: [
            Fixture.workoutSession(daysAgo: 2, []),
            Fixture.workoutSession(daysAgo: 2, []),
            inProgress,
        ])
        let weeks = log.weeks(now: Fixture.now, calendar: Self.sundayFirst)
        #expect(days(weeks).filter(\.hasWorkoutSession).count == 1)
        #expect(log.countText(locale: Fixture.locale) == "2 workouts")
    }

    /// Log leaves a workout just finished out until it comes in.
    @Test("A log leaving a workout out counts and marks without it; nil or a stranger, unchanged")
    func leavingOut() {
        let earlier = Fixture.workoutSession(daysAgo: 2, [])
        let today = Fixture.workoutSession(daysAgo: 0, [])
        let log = WorkoutLog(workoutSessions: [earlier, today])
        let without = log.leavingOut(today.id)
        #expect(without.workoutSessions == [earlier])
        let marked = days(weeks(without.workoutSessions)).filter(\.hasWorkoutSession)
        #expect(marked.count == 1, "today's square fills only once the workout comes in")
        #expect(without.countText(locale: Fixture.locale) == "1 workout")
        #expect(log.leavingOut(nil) == log)
        #expect(log.leavingOut(UUID()) == log)
        let first = WorkoutLog(workoutSessions: [today])
        #expect(first.leavingOut(today.id).workoutSessions.isEmpty, "the first ever leaves none")
    }

    @Test("The calendar follows the workouts in view: this week last, theirs last, or the first")
    func followsTheList() {
        let listed = [0, 20, 40, 60, 80].map { Fixture.workoutSession(daysAgo: $0, []) }
        let weeks = weeks(listed)
        func first(showing indices: [Int]) -> Date? {
            weeks.first(showing: Set(indices.map { listed[$0].id }), of: listed, count: 4)
        }
        #expect(first(showing: []) == nil, "with none in view it stays where it is")
        #expect(first(showing: [0, 1]) == day(2026, 10, 25), "the newest in view: this week last")
        #expect(first(showing: [1, 2]) == day(2026, 10, 11), "Sun Nov 1's week last")
        #expect(first(showing: [3, 4]) == day(2026, 8, 30), "the oldest in view: its week first")
        #expect(first(showing: [0, 1, 2, 3, 4]) == day(2026, 10, 25), "all in view: this week last")
    }

    @Test("Workouts in view too far apart for the calendar: the weeks that hold the most of them")
    func followsTheMost() {
        let listed = [0, 9, 40, 42, 44].map { Fixture.workoutSession(daysAgo: $0, []) }
        let inView = Set(listed.dropFirst().map(\.id))
        #expect(weeks(listed).first(showing: inView, of: listed, count: 4) == day(2026, 10, 4))
    }

    @Test("The calendar's month: one, the two it crosses, and the year where it isn't this one")
    func monthText() {
        func month(_ weeks: LogWeeks, from start: Date? = nil) -> String {
            weeks.monthText(from: start, count: 4, locale: Fixture.locale)
        }
        #expect(month(weeks(now: day(2026, 11, 28))) == "November")
        #expect(month(weeks()) == "October\(Self.dash)November")
        let nextYear = weeks([Fixture.workoutSession(daysAgo: 0, [])], now: day(2027, 3, 6))
        #expect(month(nextYear, from: day(2026, 12, 6)) == "December\(Self.dash)January")
        #expect(month(nextYear, from: day(2026, 11, 15)) == "November\(Self.dash)December 2026")
    }

    @Test("The bar's range: one month shortened, a year only where it isn't this one")
    func rangeAcrossMonthsAndYears() throws {
        let oneMonth = weeks(now: day(2026, 11, 28))
        #expect(range(oneMonth) == "Nov 1\(Self.dash)28")
        let newYear = weeks(
            [Fixture.workoutSession(daysAgo: 0, [])],
            now: day(2027, 3, 6),
        )
        #expect(range(newYear) == "Feb 7\(Self.dash)Mar 6")
        #expect(range(newYear, from: day(2026, 12, 6)) == "Dec 6\(Self.dash)Jan 2")
        #expect(newYear.spokenRange(from: day(2026, 12, 6), count: 4, locale: Fixture.locale)
            == "December 6 to January 2")
        #expect(range(newYear, from: day(2026, 11, 15)) == "Nov 15\(Self.dash)Dec 12, 2026")
        #expect(newYear.spokenRange(from: day(2026, 11, 15), count: 4, locale: Fixture.locale)
            == "November 15 to December 12, 2026")
        #expect(range(newYear, from: day(2020, 1, 5)) == "Feb 7\(Self.dash)Mar 6", "a week gone")
        let first = try #require(days(oneMonth).first)
        #expect(oneMonth.dayNumber(first, locale: Fixture.locale) == "1")
    }

    @Test("A day reads its date and whether a workout was done")
    func spokenDay() throws {
        let weeks = weeks([Fixture.workoutSession(daysAgo: 0, [])])
        let today = try #require(days(weeks).last)
        let yesterday = try #require(days(weeks).dropLast().last)
        #expect(weeks.spokenDay(today, locale: Fixture.locale)
            == "Today, Saturday, November 21, workout")
        #expect(weeks.spokenDay(yesterday, locale: Fixture.locale)
            == "Friday, November 20, no workout")
    }
}
