import Foundation
import Testing
import WorkoutStore

/// In `WeekFixture`'s week: training Monday, Tuesday, Thursday, Friday, and Saturday; Push,
/// Pull, Legs; Monday is Nov 23, 2026.
@Suite("The workouts coming, at their times")
struct WeekUpcomingTests {
    typealias Week = WeekFixture

    /// `WeekFixture`'s plan at 6:00 PM.
    private static let evenings = plan(WorkoutTimes(.constant, usual: 1080))

    private static func plan(_ times: WorkoutTimes, days: Set<Int> = [2, 3, 5, 6, 7]) -> WeekPlan {
        WeekPlan(trainingDays: days, order: Week.plan.order, seed: 1, times: times)
    }

    private func upcoming(
        _ plan: WeekPlan,
        _ finishes: [WorkoutFinish] = [],
        at now: Date,
        calendar: Calendar = Week.calendar,
    ) -> [UpcomingWorkout] {
        plan.upcoming(finishes: finishes, now: now, calendar: calendar) { _ in "" }
    }

    @Test("Two weeks of training days, each at the usual time, the first alone next")
    func usualTime() {
        let listed = upcoming(Self.evenings, [Week.done(Week.push, 23)], at: Week.nov(24))
        // Through Mon, Dec 7: Tue, Dec 8 is the fifteenth day.
        let days = [24, 26, 27, 28, 30, 31, 33, 34, 35, 37]
        #expect(listed.map(\.startsAt) == days.map { Week.nov($0, 18) })
        #expect(listed.map(\.isNext) == [true] + Array(repeating: false, count: 9))
        #expect(listed.prefix(4).map(\.workoutID) == [Week.pull, Week.legs, Week.push, Week.pull])
    }

    @Test("A day's own time is its alone, a day with none takes the usual, and one time is all's")
    func ownTime() {
        var times = WorkoutTimes(.variable, usual: 1080, byDay: [7: 540])
        let finishes = [Week.done(Week.push, 23)]
        let own = upcoming(Self.plan(times), finishes, at: Week.nov(24))
        #expect(own.prefix(4).map(\.startsAt)
            == [Week.nov(24, 18), Week.nov(26, 18), Week.nov(27, 18), Week.nov(28, 9)])
        times.choose(.constant)
        let one = upcoming(Self.plan(times), finishes, at: Week.nov(24))
        #expect(one[3].startsAt == Week.nov(28, 18))
        times.choose(.none)
        #expect(upcoming(Self.plan(times), finishes, at: Week.nov(24)).isEmpty)
    }

    @Test("A day with no time has none, its workout still taking its turn")
    func dayWithoutTime() {
        let thursdays = Self.plan(WorkoutTimes(.variable, byDay: [5: 1080]))
        let listed = upcoming(thursdays, [Week.done(Week.push, 23)], at: Week.nov(24))
        #expect(listed.map(\.startsAt) == [Week.nov(26, 18), Week.nov(33, 18)])
        // Tuesday's Pull is next, at no time, so none listed is.
        #expect(listed.map(\.workoutID) == [Week.legs, Week.pull])
        #expect(listed.map(\.isNext) == [false, false])
    }

    @Test("A missed workout is today's, and stays today's once its time has passed")
    func missed() {
        for hour in [9, 23] {
            let listed = upcoming(
                Self.evenings, [Week.done(Week.push, 23)], at: Week.nov(26, hour),
            )
            #expect(listed.first?.startsAt == Week.nov(26, 18))
            #expect(listed.first?.workoutID == Week.pull)
            #expect(listed.first?.isNext == true)
        }
    }

    @Test("Done before its time, a day's workout is gone, and the next day's is next")
    func doneEarly() {
        let finishes = [Week.done(Week.push, 23), Week.done(Week.pull, 24, 8)]
        let listed = upcoming(Self.evenings, finishes, at: Week.nov(24))
        #expect(listed.first?.startsAt == Week.nov(26, 18))
        #expect(listed.first?.workoutID == Week.legs)
        #expect(listed.first?.isNext == true)
    }

    @Test("A day turned off has none, and one turned on takes the usual time")
    func trainingDaysChanged() {
        var plan = Self.evenings
        plan.trainingDays = [3, 4]
        let listed = upcoming(plan, [Week.done(Week.push, 23)], at: Week.nov(24))
        #expect(listed.map(\.startsAt) == [24, 25, 31, 32].map { Week.nov($0, 18) })
    }

    @Test("With Shuffle, each day has the schedule's pick")
    func shuffled() {
        let finishes = [Week.done(Week.push, 23)]
        let plan = Self.evenings.choosing(.shuffle, finishes: finishes, now: Week.nov(24, 7))
        let queue = plan.queue(
            finishes: finishes, now: Week.nov(24), calendar: Week.calendar, count: 10,
        )
        #expect(upcoming(plan, finishes, at: Week.nov(24)).map(\.workoutID)
            == queue.map(\.workoutID))
    }

    @Test("No time, no training day, or no workout: none")
    func nothing() {
        let times = WorkoutTimes(.constant, usual: 1080)
        #expect(upcoming(Week.plan, at: Week.nov(24)).isEmpty)
        #expect(upcoming(Self.plan(times, days: []), at: Week.nov(24)).isEmpty)
        #expect(upcoming(WeekPlan(trainingDays: [3], times: times), at: Week.nov(24)).isEmpty)
    }

    /// A day the clocks change in `zone`, a time on it, and the moment it should start.
    struct ClockChange: CustomTestStringConvertible {
        let testDescription: String
        let zone: String
        let day: String
        let time: Int
        let starts: String
    }

    @Test("On a day the clocks change, it starts at its time as the clock reads", arguments: [
        ClockChange(
            testDescription: "Evening, after the clocks went forward",
            zone: "America/New_York",
            day: "2027-03-14T17:00:00Z",
            time: 1080,
            starts: "2027-03-14T22:00:00Z",
        ),
        ClockChange(
            testDescription: "2:30 AM, skipped: 3:00, the first moment after",
            zone: "America/New_York",
            day: "2027-03-14T17:00:00Z",
            time: 150,
            starts: "2027-03-14T07:00:00Z",
        ),
        ClockChange(
            testDescription: "1:30 AM, passed twice: the first",
            zone: "America/New_York",
            day: "2026-11-01T17:00:00Z",
            time: 90,
            starts: "2026-11-01T05:30:00Z",
        ),
        ClockChange(
            testDescription: "Midnight, skipped: 1:00, where the day starts",
            zone: "Africa/Cairo",
            day: "2027-04-30T10:00:00Z",
            time: 0,
            starts: "2027-04-29T22:00:00Z",
        ),
    ])
    func clocksChange(change: ClockChange) throws {
        var calendar = Week.calendar
        calendar.timeZone = try #require(TimeZone(identifier: change.zone))
        let plan = Self.plan(WorkoutTimes(.constant, usual: change.time), days: Set(1 ... 7))
        let now = try Date(change.day, strategy: .iso8601)
        let starts = try Date(change.starts, strategy: .iso8601)
        #expect(upcoming(plan, at: now, calendar: calendar).first?.startsAt == starts)
    }

    @Test("In another time zone, the same time on that clock")
    func timeZone() throws {
        var tokyo = Week.calendar
        tokyo.timeZone = try #require(TimeZone(identifier: "Asia/Tokyo"))
        // 9 a.m. Tuesday in New York, 11 p.m. in Tokyo.
        let listed = upcoming(Self.evenings, at: Week.nov(24), calendar: tokyo)
        #expect(try listed.first?.startsAt == Date("2026-11-24T09:00:00Z", strategy: .iso8601))
    }

    @Test("A time outside the day, or for no weekday, is none")
    func outOfRange() {
        var times = WorkoutTimes(.variable, usual: 1440, byDay: [2: -1, 3: 0, 8: 60])
        #expect(times == WorkoutTimes(.variable, byDay: [3: 0]))
        times.setUsual(-1)
        times.set(1440, on: 3)
        times.set(60, on: 0)
        #expect(times == WorkoutTimes(.variable))
    }
}
