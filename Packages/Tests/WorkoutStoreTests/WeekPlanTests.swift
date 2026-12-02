import Foundation
import Testing
import WorkoutStore

/// The week of the drawings: training Monday, Tuesday, Thursday, Friday, and Saturday; Push,
/// Pull, Legs in that order; Monday is Nov 23, 2026.
enum WeekFixture {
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

    static let plan = WeekPlan(trainingDays: [2, 3, 5, 6, 7], order: [push, pull, legs], seed: 1)

    /// Nov `day`, 2026, at `hour`.
    static func nov(_ day: Int, _ hour: Int = 9) -> Date {
        calendar.date(from: DateComponents(year: 2026, month: 11, day: day, hour: hour)) ?? .now
    }

    static func done(_ id: UUID, _ day: Int, _ hour: Int = 18) -> WorkoutFinish {
        WorkoutFinish(workoutID: id, endedAt: nov(day, hour))
    }

    static func upNext(_ finishes: [WorkoutFinish], on day: Int) -> UpNext? {
        upNext(plan, finishes, on: day)
    }

    static func line(_ finishes: [WorkoutFinish], on day: Int) -> String? {
        line(plan, finishes, on: day)
    }

    static func upNext(_ plan: WeekPlan, _ finishes: [WorkoutFinish], on day: Int) -> UpNext? {
        plan.upNext(finishes: finishes, now: nov(day), calendar: calendar)
    }

    static func line(_ plan: WeekPlan, _ finishes: [WorkoutFinish], on day: Int) -> String? {
        upNext(plan, finishes, on: day)?.line(
            now: nov(day),
            calendar: calendar,
            locale: Locale(identifier: "en_US"),
        )
    }
}

@Suite("What the week plan has up")
struct WeekPlanTests {
    typealias Week = WeekFixture

    @Test("Done on its day, the next in the order is up on the next day you train")
    func onTime() throws {
        let finishes = [Week.done(Week.push, 23)]
        let upNext = try #require(Week.upNext(finishes, on: 24))
        #expect(upNext.workoutID == Week.pull)
        #expect(upNext.isUp)
        #expect(upNext.upFrom == Week.calendar.startOfDay(for: Week.nov(24)))
        #expect(Week.line(finishes, on: 24) == "Up today")
    }

    @Test("A missed workout stays up through a rest day and the next day you train")
    func missed() {
        let finishes = [Week.done(Week.push, 23)]
        #expect(Week.upNext(finishes, on: 25)?.workoutID == Week.pull)
        #expect(Week.line(finishes, on: 25) == "Up next, since Tuesday")
        #expect(Week.upNext(finishes, on: 26)?.workoutID == Week.pull)
        #expect(Week.line(finishes, on: 26) == "Up next, since Tuesday")
        #expect(Week.line(finishes, on: 30) == "Up next, since Tuesday")
        // A week or more on, the day reads as a date: "Nov 31" is Dec 1.
        #expect(Week.line(finishes, on: 31) == "Up next, since Nov 24")
    }

    @Test("Short, as a Routine row leads with it, a missed workout's line drops its since")
    func shortLine() {
        let short = { (finishes: [WorkoutFinish], day: Int) in
            Week.upNext(finishes, on: day)?.line(
                now: Week.nov(day),
                calendar: Week.calendar,
                locale: Locale(identifier: "en_US"),
                short: true,
            )
        }
        let pushDone = [Week.done(Week.push, 23)]
        #expect(short(pushDone, 24) == "Up today")
        #expect(short(pushDone, 25) == "Up next")
        // Done on Wednesday's rest day, Legs waits for Thursday.
        #expect(short(pushDone + [Week.done(Week.pull, 25)], 25) == "Up Thursday")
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
        #expect(Week.upNext(finishes, on: 25)?.workoutID == Week.pull)
        #expect(Week.line(finishes, on: 25) == "Up next, since Tuesday")
    }

    @Test("Removing the one up closes the order, the next one up from the same day")
    func removed() {
        var plan = Week.plan
        plan.remove(Week.pull)
        let finishes = [Week.done(Week.push, 23)]
        #expect(Week.upNext(plan, finishes, on: 25)?.workoutID == Week.legs)
        #expect(Week.line(plan, finishes, on: 25) == "Up next, since Tuesday")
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
        let plan = WeekPlan(order: Week.plan.order)
        let upNext = try #require(Week.upNext(plan, [Week.done(Week.push, 23)], on: 24))
        #expect(upNext.workoutID == Week.pull)
        #expect(!upNext.isUp)
        #expect(upNext.upFrom == nil)
        #expect(Week.line(plan, [], on: 24) == nil)
    }

    @Test("With no workout in the order there is no next")
    func noOrder() {
        #expect(Week.upNext(WeekPlan(trainingDays: [2, 3]), [], on: 23) == nil)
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

    @Test("Made on a day you train and never done, the first stays up from the day it was made")
    func neverDone() {
        var plan = Week.plan
        plan.markStart(at: Week.nov(23, 7), calendar: Week.calendar)
        #expect(Week.line(plan, [], on: 23) == "Up today")
        #expect(Week.line(plan, [], on: 25) == "Up next, since Monday")
        #expect(Week.upNext(plan, [], on: 25)?.workoutID == Week.push)
    }

    @Test("Made on a rest day, the first is up from the next day you train")
    func madeOnRestDay() {
        var plan = Week.plan
        plan.markStart(at: Week.nov(25), calendar: Week.calendar)
        #expect(Week.line(plan, [], on: 25) == "Up Thursday")
        #expect(Week.line(plan, [], on: 27) == "Up next, since Thursday")
    }

    @Test("A plan starts at its first workout, whatever was done before its start day")
    func doneBeforeStart() {
        var plan = Week.plan
        plan.markStart(at: Week.nov(25, 20), calendar: Week.calendar)
        let finishes = [Week.done(Week.push, 16)]
        #expect(Week.upNext(plan, finishes, on: 26)?.workoutID == Week.push)
        #expect(Week.line(plan, finishes, on: 26) == "Up today")
        // Done once it started, it counts.
        let since = finishes + [Week.done(Week.push, 26)]
        #expect(Week.upNext(plan, since, on: 27)?.workoutID == Week.pull)
    }

    @Test("A plan started in the evening counts what was done that morning, never up again today")
    func doneEarlierOnStartDay() {
        var plan = Week.plan
        plan.markStart(at: Week.nov(25, 23), calendar: Week.calendar)
        let finishes = [Week.done(Week.push, 25, 8)]
        let up = Week.upNext(plan, finishes, on: 25)
        #expect(up?.workoutID == Week.pull)
        #expect(up?.isUp == false)
    }

    @Test("A plan starts once it has a day and a workout, and again after it is emptied")
    func start() {
        var plan = WeekPlan(trainingDays: [2])
        plan.markStart(at: Week.nov(23), calendar: Week.calendar)
        #expect(plan.startedAt == nil)
        plan.add(Week.push)
        plan.markStart(at: Week.nov(23), calendar: Week.calendar)
        #expect(plan.startedAt == Week.nov(23, 0))
        plan.markStart(at: Week.nov(24), calendar: Week.calendar)
        #expect(plan.startedAt == Week.nov(23, 0))
        plan.remove(Week.push)
        #expect(plan.startedAt == nil)
        #expect(plan.keeping([]).startedAt == nil)
    }
}
