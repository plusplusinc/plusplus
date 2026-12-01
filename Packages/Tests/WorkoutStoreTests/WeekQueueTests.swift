import Foundation
import Testing
import WorkoutStore

/// In `WeekFixture`'s week: training Monday, Tuesday, Thursday, Friday, and Saturday; Push,
/// Pull, Legs; Monday is Nov 23, 2026 ("Nov 31" is Dec 1).
@Suite("What the week plan puts on each coming day")
struct WeekQueueTests {
    typealias Week = WeekFixture

    /// The listed days, as November's day numbers, each with its workout.
    private func coming(_ finishes: [WorkoutFinish], on day: Int, hour: Int = 9) -> [Entry] {
        coming(Week.plan, finishes, on: day, hour: hour)
    }

    private func coming(
        _ plan: WeekPlan,
        _ finishes: [WorkoutFinish],
        on day: Int,
        hour: Int = 9,
    ) -> [Entry] {
        plan.queue(finishes: finishes, now: Week.nov(day, hour), calendar: Week.calendar)
            .map { coming in
                let first = Week.calendar.startOfDay(for: Week.nov(1))
                let offset = Week.calendar.dateComponents([.day], from: first, to: coming.day).day
                return Entry(day: (offset ?? 0) + 1, workout: coming.workoutID)
            }
    }

    private struct Entry: Equatable {
        let day: Int
        let workout: UUID

        init(day: Int, workout: UUID) {
            self.day = day
            self.workout = workout
        }

        init(_ day: Int, _ workout: UUID) {
            self.init(day: day, workout: workout)
        }
    }

    @Test("On time, the one up is today's and each day you train after takes the next, around")
    func onTime() {
        let listed = coming([Week.done(Week.push, 23)], on: 24)
        #expect(listed == [
            Entry(24, Week.pull), Entry(26, Week.legs), Entry(27, Week.push), Entry(28, Week.pull),
        ])
    }

    @Test("A missed workout that slid is listed today, then the order goes on from it")
    func missed() {
        let finishes = [Week.done(Week.push, 23)]
        #expect(Array(coming(finishes, on: 26).prefix(3)) == [
            Entry(26, Week.pull), Entry(27, Week.legs), Entry(28, Week.push),
        ])
        // Today is a day off, and the one up is still up: it is today's.
        #expect(Array(coming(finishes, on: 25).prefix(2)) == [
            Entry(25, Week.pull), Entry(26, Week.legs),
        ])
    }

    @Test("On a day off with nothing missed, the list starts on the next day you train")
    func todayOff() {
        let listed = coming([Week.done(Week.pull, 24)], on: 25)
        #expect(Array(listed.prefix(2)) == [Entry(26, Week.legs), Entry(27, Week.push)])
    }

    @Test("Done today, the list starts on the next day you train")
    func doneToday() {
        let listed = coming([Week.done(Week.push, 23)], on: 23, hour: 20)
        #expect(listed.first == Entry(24, Week.pull))
    }

    @Test("A new order changes what each day takes")
    func reordered() {
        var plan = Week.plan
        plan.reorder([Week.push, Week.legs, Week.pull])
        #expect(Array(coming(plan, [Week.done(Week.push, 23)], on: 24).prefix(3)) == [
            Entry(24, Week.legs), Entry(26, Week.pull), Entry(27, Week.push),
        ])
    }

    @Test("A day turned off is skipped")
    func dayTurnedOff() {
        var plan = Week.plan
        plan.trainingDays.remove(5)
        #expect(Array(coming(plan, [Week.done(Week.push, 23)], on: 24).prefix(3)) == [
            Entry(24, Week.pull), Entry(27, Week.legs), Entry(28, Week.push),
        ])
    }

    @Test("With one workout, every day you train takes it")
    func oneWorkout() {
        let plan = WeekPlan(trainingDays: [2, 5], order: [Week.push])
        #expect(Array(coming(plan, [Week.done(Week.push, 23)], on: 24).prefix(3)) == [
            Entry(26, Week.push), Entry(30, Week.push), Entry(33, Week.push),
        ])
    }

    @Test("Four are listed, however far off the fourth")
    func fourListed() {
        #expect(coming([Week.done(Week.push, 23)], on: 24).count == 4)
        let mondays = WeekPlan(trainingDays: [2], order: Week.plan.order)
        #expect(coming(mondays, [Week.done(Week.push, 23)], on: 24).map(\.day) == [30, 37, 44, 51])
    }

    @Test("The preview names today, the weekdays of the next six days, then dates")
    func dayWords() {
        let mondays = WeekPlan(trainingDays: [2, 3], order: Week.plan.order)
        let words = mondays.queue(finishes: [], now: Week.nov(24), calendar: Week.calendar)
            .map { $0.dayWord(now: Week.nov(24), calendar: Week.calendar, locale: Week.locale) }
        // From a plan never started: today, then Monday, Tuesday a week on, and Monday after.
        #expect(words == ["today", "Monday", "Dec 1", "Dec 7"])
    }

    @Test("With no days chosen or no workouts, nothing is listed")
    func nothing() {
        let noDays = WeekPlan(trainingDays: [], order: [Week.push])
        let noWorkouts = WeekPlan(trainingDays: [2, 3], order: [])
        #expect(coming(noDays, [], on: 24).isEmpty)
        #expect(coming(noWorkouts, [], on: 24).isEmpty)
    }
}
