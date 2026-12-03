import Foundation
import Testing
import WorkoutStore

/// Routine's rows with Loop: the order from the workout next, around, and a change on Routine
/// holding the top row next until a workout is finished. Push, Pull, Legs, Arms, trained every
/// day from Monday Nov 23, 2026 (`WeekFixture`'s calendar).
@Suite("Routine's rows with Loop")
struct WeekRowsTests {
    typealias Week = WeekFixture

    private static let arms = UUID()
    private static let four = [Week.push, Week.pull, Week.legs, arms]
    private static let plan = WeekPlan(trainingDays: Set(1 ... 7), order: four, seed: 9)

    private func rows(_ plan: WeekPlan, _ finishes: [WorkoutFinish], on day: Int) -> [UUID] {
        plan.rows(finishes: finishes, now: Week.nov(day, 20), calendar: Week.calendar)
    }

    /// `plan` changed to `changed` on Routine, as the session settles it.
    private func settled(_ changed: WeekPlan, from plan: WeekPlan, _ finishes: [WorkoutFinish])
        -> WeekPlan
    {
        var settled = changed
        settled.settle(from: plan, finishes: finishes)
        return settled
    }

    @Test("The list starts at the one next and runs on around, the one done last at the bottom")
    func rotation() {
        #expect(rows(Self.plan, [], on: 23) == Self.four)
        let finishes = [Week.done(Week.pull, 23)]
        #expect(rows(Self.plan, finishes, on: 24) == [Week.legs, Self.arms, Week.push, Week.pull])
    }

    @Test("Done today, the next is on top for the next day, and the one done is at the bottom")
    func doneToday() {
        let finishes = [Week.done(Week.legs, 23)]
        let shown = rows(Self.plan, finishes, on: 23)
        #expect(shown.first == Self.arms)
        #expect(shown.last == Week.legs)
        #expect(Week.upNext(Self.plan, finishes, on: 23)?.isUp == false)
        #expect(WeekPlan.finished(on: Week.nov(23), finishes: finishes, calendar: Week.calendar)
            == [Week.legs])
        #expect(WeekPlan.finished(on: Week.nov(24), finishes: finishes, calendar: Week.calendar)
            .isEmpty)
    }

    @Test("A row dragged to the top is next, the rows as dropped, until a workout is finished")
    func dragToTop() {
        let finishes = [Week.done(Week.pull, 23)]
        // Shown: Legs, Arms, Push, Pull. Push dragged to the top.
        let dropped = [Week.push, Week.legs, Self.arms, Week.pull]
        var changed = Self.plan
        changed.reorder(dropped)
        let plan = settled(changed, from: Self.plan, finishes)
        #expect(rows(plan, finishes, on: 24) == dropped)
        #expect(Week.upNext(plan, finishes, on: 24)?.workoutID == Week.push)
        // Push done: the order goes on from it.
        let after = finishes + [Week.done(Week.push, 24)]
        #expect(rows(plan, after, on: 25) == [Week.legs, Self.arms, Week.pull, Week.push])
        // Something else done instead also ends the hold, the order going on from that one.
        let other = finishes + [Week.done(Self.arms, 24)]
        #expect(rows(plan, other, on: 25) == [Week.pull, Week.push, Week.legs, Self.arms])
    }

    @Test("The one done last dragged to the top is next, though Loop's next would follow it")
    func doneLastToTop() {
        let finishes = [Week.done(Week.pull, 23)]
        let dropped = [Week.pull, Week.legs, Self.arms, Week.push]
        var changed = Self.plan
        changed.reorder(dropped)
        let plan = settled(changed, from: Self.plan, finishes)
        #expect(rows(plan, finishes, on: 23) == dropped)
    }

    @Test(
        "The one done last dragged to the top is next where the rows dropped are the stored order",
    )
    func doneLastToTopAsStored() {
        // Push, first in the order, done: shown Pull, Legs, Arms, Push. Push dragged to the top
        // leaves the rows as the order is stored.
        let finishes = [Week.done(Week.push, 23)]
        #expect(rows(Self.plan, finishes, on: 24) == [Week.pull, Week.legs, Self.arms, Week.push])
        var changed = Self.plan
        changed.reorder(Self.four)
        var plan = changed
        plan.settle(from: Self.plan, finishes: finishes, reordered: true)
        #expect(rows(plan, finishes, on: 24) == Self.four)
        #expect(Week.upNext(plan, finishes, on: 24)?.workoutID == Week.push)
    }

    @Test("A reorder below the top keeps the top next, the rows as dropped")
    func reorderBelowTop() {
        let finishes = [Week.done(Week.pull, 23)]
        // Shown: Legs, Arms, Push, Pull. Pull dragged above Push.
        let dropped = [Week.legs, Self.arms, Week.pull, Week.push]
        var changed = Self.plan
        changed.reorder(dropped)
        let plan = settled(changed, from: Self.plan, finishes)
        #expect(rows(plan, finishes, on: 24) == dropped)
    }

    @Test("A workout added goes at the bottom and one taken out leaves the rest where they were")
    func addAndRemove() {
        let finishes = [Week.done(Week.pull, 23)]
        let added = UUID()
        var adding = Self.plan
        adding.add(added)
        let plan = settled(adding, from: Self.plan, finishes)
        #expect(rows(plan, finishes, on: 24)
            == [Week.legs, Self.arms, Week.push, Week.pull, added])
        var removing = plan
        removing.remove(Week.legs)
        let removed = settled(removing, from: plan, finishes)
        #expect(rows(removed, finishes, on: 24) == [Self.arms, Week.push, Week.pull, added])
    }

    @Test("Days changed leave the order and what is next alone")
    func daysChanged() {
        let finishes = [Week.done(Week.pull, 23)]
        var changed = Self.plan
        changed.trainingDays = [2, 4]
        let plan = settled(changed, from: Self.plan, finishes)
        #expect(plan.shuffle == nil)
        #expect(rows(plan, finishes, on: 24) == rows(Self.plan, finishes, on: 24))
    }
}
