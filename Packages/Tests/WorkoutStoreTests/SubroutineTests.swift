import Foundation
import Testing
import WorkoutRules

/// The week of the drawings: training Monday, Tuesday, Thursday, Friday, and Saturday; Push,
/// Pull, Legs in that order; Monday is Nov 23, 2026.
enum RoutineFixture {
    static let push = UUID()
    static let pull = UUID()
    static let legs = UUID()
    static let calendar: Calendar = {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "America/New_York") ?? .gmt
        calendar.locale = Locale(identifier: "en_US")
        return calendar
    }()

    static let locale = Locale(identifier: "en_US")

    static let plan = Subroutine(trainingDays: [2, 3, 5, 6, 7], order: [push, pull, legs], seed: 1)

    /// Nov `day`, 2026, at `hour` and `minute`.
    static func nov(_ day: Int, _ hour: Int = 9, _ minute: Int = 0) -> Date {
        calendar.date(from: DateComponents(
            year: 2026,
            month: 11,
            day: day,
            hour: hour,
            minute: minute,
        )) ?? .now
    }

    /// Finished on Nov `day` at `hour`, begun an hour before, and stored for `subroutine`.
    static func done(
        _ id: UUID,
        _ day: Int,
        _ hour: Int = 18,
        for subroutine: UUID? = nil,
    ) -> WorkoutFinish {
        WorkoutFinish(
            workoutID: id,
            startedAt: nov(day, hour - 1),
            endedAt: nov(day, hour),
            subroutineID: subroutine,
        )
    }

    static func upNext(_ finishes: [WorkoutFinish], on day: Int) -> UpNext? {
        upNext(plan, finishes, on: day)
    }

    static func line(_ finishes: [WorkoutFinish], on day: Int) -> String? {
        line(plan, finishes, on: day)
    }

    static func upNext(_ plan: Subroutine, _ finishes: [WorkoutFinish], on day: Int) -> UpNext? {
        plan.upNext(finishes: finishes, now: nov(day), calendar: calendar)
    }

    static func line(_ plan: Subroutine, _ finishes: [WorkoutFinish], on day: Int) -> String? {
        upNext(plan, finishes, on: day)?.line(
            now: nov(day),
            calendar: calendar,
            locale: Locale(identifier: "en_US"),
        )
    }
}

@Suite("What the routine has up")
struct SubroutineTests {
    typealias Week = RoutineFixture

    @Test("Done on its day, the next in the order is up on the next day you train")
    func onTime() throws {
        let finishes = [Week.done(Week.push, 23)]
        let upNext = try #require(Week.upNext(finishes, on: 24))
        #expect(upNext.workoutID == Week.pull)
        #expect(upNext.isUp)
        #expect(upNext.upFrom == Week.calendar.startOfDay(for: Week.nov(24)))
        #expect(Week.line(finishes, on: 24) == "Up today")
    }

    @Test("A workout that ends after midnight is the day it began's: the next day's is still up")
    func endsAfterMidnight() throws {
        // Push, from 11:30 p.m. Monday to 12:20 a.m. Tuesday.
        let finishes = [WorkoutFinish(
            workoutID: Week.push,
            startedAt: Week.nov(23, 23, 30),
            endedAt: Week.nov(24, 0, 20),
        )]
        let upNext = try #require(Week.upNext(finishes, on: 24))
        #expect(upNext.workoutID == Week.pull)
        #expect(upNext.isUp)
        #expect(Week.line(finishes, on: 24) == "Up today")
        let tuesday = Week.plan.outlook(
            finishes: finishes,
            now: Week.nov(24),
            calendar: Week.calendar,
        )
        #expect(tuesday.doneToday.isEmpty)
        let monday = Week.plan.outlook(
            finishes: finishes,
            now: Week.nov(23, 23, 59),
            calendar: Week.calendar,
        )
        #expect(monday.doneToday == [Week.push])
    }

    @Test("A missed workout waits out a rest day, then is up the next day you train")
    func missed() throws {
        let finishes = [Week.done(Week.push, 23)]
        let restDay = try #require(Week.upNext(finishes, on: 25))
        #expect(restDay.workoutID == Week.pull)
        #expect(!restDay.isUp)
        #expect(restDay.upFrom == Week.calendar.startOfDay(for: Week.nov(26)))
        #expect(Week.line(finishes, on: 25) == "Up Thursday")
        #expect(Week.upNext(finishes, on: 26)?.workoutID == Week.pull)
        #expect(Week.line(finishes, on: 26) == "Up next, since Tuesday")
        #expect(Week.line(finishes, on: 30) == "Up next, since Tuesday")
        // A week or more on, the day reads as a date: "Nov 31" is Dec 1.
        #expect(Week.line(finishes, on: 31) == "Up next, since Nov 24")
    }

    /// A day's words from `today`, both in November 2026 ("Nov 31" is Dec 1), in a week
    /// starting on `firstWeekday`.
    private func words(_ day: Int, from today: Int, firstWeekday: Int = 1) -> String {
        var calendar = Week.calendar
        calendar.firstWeekday = firstWeekday
        return UpNext.dayWords(
            on: Week.nov(day, 6),
            now: Week.nov(today),
            calendar: calendar,
            locale: Week.locale,
        )
    }

    @Test("A row's day reads Today, then the weekday up to six days ahead")
    func dayWordsThisWeek() {
        // Tuesday Nov 24, in a week from Sunday Nov 22.
        #expect(words(24, from: 24) == "Today")
        #expect(words(26, from: 24) == "Thursday")
        // Next week's Monday, six days ahead, is still just Monday.
        #expect(words(30, from: 24) == "Monday")
        #expect(UpNext.coming(
            on: Week.nov(26),
            now: Week.nov(24),
            calendar: Week.calendar,
            locale: Week.locale,
        ) == "Up Thursday")
    }

    @Test("A day a week or more ahead reads Next and its weekday while in the next week")
    func dayWordsNextWeek() {
        // From Tuesday Nov 24: next week runs Sunday Nov 29 to Saturday Dec 5.
        #expect(words(31, from: 24) == "Next Tuesday")
        #expect(words(35, from: 24) == "Next Saturday")
        // From Saturday Nov 28, a week on is Saturday Dec 5, the next week's last day.
        #expect(words(35, from: 28) == "Next Saturday")
        #expect(UpNext.coming(
            on: Week.nov(31),
            now: Week.nov(24),
            calendar: Week.calendar,
            locale: Week.locale,
        ) == "Up next Tuesday")
    }

    @Test("A day past the next week reads its weekday, month, and day")
    func dayWordsLater() {
        #expect(words(36, from: 24) == "Sunday, Dec 6")
        #expect(words(36, from: 28) == "Sunday, Dec 6")
        #expect(UpNext.coming(
            on: Week.nov(36),
            now: Week.nov(24),
            calendar: Week.calendar,
            locale: Week.locale,
        ) == "Up Sunday, Dec 6")
    }

    @Test("In a week starting Monday, next week ends a day later, on Sunday")
    func dayWordsMondayWeek() {
        // From Tuesday Nov 24, next week runs Monday Nov 30 to Sunday Dec 6.
        #expect(words(30, from: 24, firstWeekday: 2) == "Monday")
        #expect(words(36, from: 24, firstWeekday: 2) == "Next Sunday")
        #expect(words(37, from: 24, firstWeekday: 2) == "Monday, Dec 7")
        // From Sunday Nov 29, the week's last day: a week on, Sunday Dec 6, is next week's.
        #expect(words(36, from: 29, firstWeekday: 2) == "Next Sunday")
        #expect(words(37, from: 29, firstWeekday: 2) == "Monday, Dec 7")
    }

    @Test("A later day is counted in days, by the calendar rather than the hour; today isn't")
    func daysAhead() {
        func ahead(_ day: Int, inSentence: Bool = false) -> String? {
            UpNext.daysAhead(
                to: Week.nov(day, 6),
                now: Week.nov(24, 23),
                calendar: Week.calendar,
                locale: Week.locale,
                inSentence: inSentence,
            )
        }
        #expect(ahead(23) == nil)
        #expect(ahead(24) == nil)
        #expect(ahead(25) == "Tomorrow")
        #expect(ahead(26) == "In 2 days")
        #expect(ahead(31) == "In 7 days")
        #expect(ahead(40) == "In 16 days")
        #expect(ahead(25, inSentence: true) == "tomorrow")
        #expect(ahead(26, inSentence: true) == "in 2 days")
    }

    @Test("Done on a rest day, the order moves on, and the next is up from the next day you train")
    func doneOnRestDay() throws {
        let finishes = [Week.done(Week.push, 23), Week.done(Week.pull, 25)]
        let later = try #require(Week.upNext(finishes, on: 25))
        #expect(later.workoutID == Week.legs)
        #expect(!later.isUp)
        #expect(Week.line(finishes, on: 25) == "Up Thursday")
        #expect(Week.line(finishes, on: 26) == "Up today")
    }

    @Test("Done out of order, the order goes on from the one done")
    func outOfOrder() {
        let finishes = [Week.done(Week.push, 23), Week.done(Week.legs, 24)]
        #expect(Week.upNext(finishes, on: 26)?.workoutID == Week.push)
        #expect(Week.line(finishes, on: 26) == "Up today")
    }

    @Test("Two done in one day move the order on twice, the next up from the next day you train")
    func twoInADay() {
        let finishes = [Week.done(Week.push, 23, 8), Week.done(Week.pull, 23, 19)]
        #expect(Week.upNext(finishes, on: 23)?.workoutID == Week.legs)
        #expect(Week.upNext(finishes, on: 23)?.isUp == false)
        #expect(Week.line(finishes, on: 24) == "Up today")
    }

    @Test("A workout not in the order changes nothing")
    func notInOrder() {
        let finishes = [Week.done(Week.push, 23), Week.done(UUID(), 24)]
        #expect(Week.upNext(finishes, on: 26)?.workoutID == Week.pull)
        #expect(Week.line(finishes, on: 26) == "Up next, since Tuesday")
    }

    @Test("Removing the one up closes the order, the next one up from the same day")
    func removed() {
        var plan = Week.plan
        plan.remove(Week.pull)
        let finishes = [Week.done(Week.push, 23)]
        #expect(Week.upNext(plan, finishes, on: 26)?.workoutID == Week.legs)
        #expect(Week.line(plan, finishes, on: 26) == "Up next, since Tuesday")
    }

    @Test("A deleted workout drops out of the order, and its finishes count no more")
    func deleted() {
        let plan = Week.plan.keeping([Week.pull, Week.legs])
        #expect(plan.order == [Week.pull, Week.legs])
        let finishes = [Week.done(Week.push, 23)]
        #expect(Week.upNext(plan, finishes, on: 24)?.workoutID == Week.pull)
    }

    @Test("With no days chosen nothing is ever up, though the order still has a next")
    func noDays() throws {
        let plan = Subroutine(order: Week.plan.order)
        let upNext = try #require(Week.upNext(plan, [Week.done(Week.push, 23)], on: 24))
        #expect(upNext.workoutID == Week.pull)
        #expect(!upNext.isUp)
        #expect(upNext.upFrom == nil)
        #expect(Week.line(plan, [], on: 24) == nil)
    }

    @Test("With no workout in the order there is no next")
    func noOrder() {
        #expect(Week.upNext(Subroutine(trainingDays: [2, 3]), [], on: 23) == nil)
    }

    @Test("With none done, the first is up on a day you train, and from the next on a rest day")
    func noneDone() {
        #expect(Week.line([], on: 23) == "Up today")
        #expect(Week.upNext([], on: 25)?.workoutID == Week.push)
        #expect(Week.line([], on: 25) == "Up Thursday")
    }

    @Test("A drag puts the order in its new order, and an add never repeats one")
    func reorder() {
        var plan = Week.plan
        plan.reorder([Week.legs, Week.push, Week.pull])
        #expect(plan.order == [Week.legs, Week.push, Week.pull])
        // A workout the list didn't show keeps its turn after the rest; one not in it is left.
        plan.reorder([Week.pull, UUID(), Week.legs])
        #expect(plan.order == [Week.pull, Week.legs, Week.push])
        plan.add(Week.push)
        #expect(plan.order == [Week.pull, Week.legs, Week.push])
    }

    @Test("Never done, the first is up today on a day you train, else the next, never behind")
    func neverDone() {
        #expect(Week.line([], on: 23) == "Up today")
        #expect(Week.line([], on: 25) == "Up Thursday")
        #expect(Week.upNext([], on: 25)?.workoutID == Week.push)
        #expect(Week.line([], on: 27) == "Up today")
    }

    @Test("Every finish of a workout in the order counts, however long before")
    func everyFinishCounts() {
        let finishes = [Week.done(Week.push, 2)]
        #expect(Week.upNext(finishes, on: 26)?.workoutID == Week.pull)
        // Done this morning, it is not up again today.
        let morning = [Week.done(Week.push, 26, 8)]
        #expect(Week.upNext(morning, on: 26)?.workoutID == Week.pull)
        #expect(Week.upNext(morning, on: 26)?.isUp == false)
    }

    @Test("A plan that has a Shuffle seed keeps it when given another")
    func seedGivenOnce() {
        var plan = Week.plan
        plan.giveSeed(99)
        #expect(plan.seed == Week.plan.seed)
    }
}
