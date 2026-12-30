import Foundation
import Testing
import WorkoutStore

/// In `RoutineFixture`'s week: training Monday, Tuesday, Thursday, Friday, and Saturday; Push,
/// Pull, Legs; Monday is Nov 23, 2026 ("Nov 31" is Dec 1).
@Suite("What the routine puts on each coming day")
struct SubroutineQueueTests {
    typealias Week = RoutineFixture

    /// The listed days, as November's day numbers, each with its workout.
    private func coming(_ finishes: [WorkoutFinish], on day: Int, hour: Int = 9) -> [Entry] {
        coming(Week.plan, finishes, on: day, hour: hour)
    }

    private func coming(
        _ plan: Subroutine,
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
        // Today is a day off: the missed one waits for the next day you train.
        #expect(Array(coming(finishes, on: 25).prefix(2)) == [
            Entry(26, Week.pull), Entry(27, Week.legs),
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
        let plan = Subroutine(trainingDays: [2, 5], order: [Week.push])
        #expect(Array(coming(plan, [Week.done(Week.push, 23)], on: 24).prefix(3)) == [
            Entry(26, Week.push), Entry(30, Week.push), Entry(33, Week.push),
        ])
    }

    @Test("Four are listed, however far off the fourth")
    func fourListed() {
        #expect(coming([Week.done(Week.push, 23)], on: 24).count == 4)
        let mondays = Subroutine(trainingDays: [2], order: Week.plan.order)
        #expect(coming(mondays, [Week.done(Week.push, 23)], on: 24).map(\.day) == [30, 37, 44, 51])
    }

    /// The first `count` days of `plan`'s schedule from Nov `day`, as November's day numbers.
    private func schedule(
        _ plan: Subroutine,
        _ finishes: [WorkoutFinish],
        on day: Int,
        count: Int,
    ) -> [Entry] {
        plan.queue(finishes: finishes, now: Week.nov(day), calendar: Week.calendar, count: count)
            .map { coming in
                let first = Week.calendar.startOfDay(for: Week.nov(1))
                let offset = Week.calendar.dateComponents([.day], from: first, to: coming.day).day
                return Entry(day: (offset ?? 0) + 1, workout: coming.workoutID)
            }
    }

    @Test(
        "A day of the schedule reads the same however far it is asked for, Loop or Shuffle",
        arguments: [Subroutine.Ordering.loop, .shuffle],
    )
    func scheduleWindows(ordering: Subroutine.Ordering) {
        let finishes = [Week.done(Week.push, 23)]
        let plan = Week.plan.choosing(ordering, finishes: finishes, now: Week.nov(24, 7))
        let far = schedule(plan, finishes, on: 24, count: 100)
        for count in [1, 7, 12, 19] {
            #expect(schedule(plan, finishes, on: 24, count: count) == Array(far.prefix(count)))
        }
    }

    @Test("The schedule starts on the next day you train, today if you train today")
    func scheduleFromToday() {
        let missed = schedule(Week.plan, [Week.done(Week.push, 23)], on: 25, count: 60)
        #expect(missed.first == Entry(26, Week.pull))
        let off = schedule(Week.plan, [Week.done(Week.pull, 24)], on: 25, count: 60)
        #expect(off.first?.day == 26)
        #expect(missed.allSatisfy { $0.day >= 25 } && off.allSatisfy { $0.day >= 25 })
    }

    @Test(
        "Every workout in the order has a day, however far out, Loop or Shuffle",
        arguments: [Subroutine.Ordering.loop, .shuffle],
    )
    func everyOneHasADay(ordering: Subroutine.Ordering) {
        // Thursdays only, five workouts: the fifth is five Thursdays out, past four weeks.
        let five = (0 ..< 5).map { _ in UUID() }
        let finishes = [Week.done(five[1], 23)]
        let plan = Subroutine(trainingDays: [5], order: five, seed: 3)
            .choosing(ordering, finishes: finishes, now: Week.nov(24, 7))
        let days = plan.outlook(finishes: finishes, now: Week.nov(24), calendar: Week.calendar).days
        #expect(Set(days.keys) == Set(five))
        #expect(days.values.max() == Week.calendar.startOfDay(for: Week.nov(26 + 28)))
    }

    @Test("The other ordering is what choosing it now gives, and the plan is unchanged")
    func otherOrdering() {
        let finishes = [Week.done(Week.push, 23)]
        let now = Week.nov(24, 7)
        var loop = Week.plan
        loop.giveSeed(7)
        let unchosen = loop
        let previewed = schedule(
            loop.choosing(.shuffle, finishes: finishes, now: now),
            finishes,
            on: 24,
            count: 7,
        )
        #expect(loop == unchosen)
        #expect(loop.ordering == .loop && loop.shuffle == nil)
        var shuffled = loop
        shuffled.choose(.shuffle, finishes: finishes, now: now)
        #expect(schedule(shuffled, finishes, on: 24, count: 7) == previewed)
        var back = shuffled
        back.choose(.loop, finishes: finishes, now: now)
        let previewedBack = shuffled.choosing(.loop, finishes: finishes, now: now)
        #expect(schedule(previewedBack, finishes, on: 24, count: 7)
            == schedule(back, finishes, on: 24, count: 7))
    }

    @Test("With no days chosen or no workouts, nothing is listed")
    func nothing() {
        let noDays = Subroutine(trainingDays: [], order: [Week.push])
        let noWorkouts = Subroutine(trainingDays: [2, 3], order: [])
        #expect(coming(noDays, [], on: 24).isEmpty)
        #expect(coming(noWorkouts, [], on: 24).isEmpty)
    }
}
