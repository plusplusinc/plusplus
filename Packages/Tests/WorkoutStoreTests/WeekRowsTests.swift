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

    /// When the edits are made: after the finishes on Nov 23, before any on Nov 24.
    private static let editedAt = Week.nov(23, 19)

    /// `plan` as Routine's `edit` leaves it.
    private func edited(_ plan: WeekPlan, _ edit: (inout WeekPlan) -> Void) -> WeekPlan {
        var edited = plan
        edit(&edited)
        return edited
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
        let plan = edited(Self.plan) {
            $0.reorder(dropped, finishes: finishes, now: Self.editedAt)
        }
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
        let plan = edited(Self.plan) {
            $0.reorder(dropped, finishes: finishes, now: Self.editedAt)
        }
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
        let plan = edited(Self.plan) {
            $0.reorder(Self.four, finishes: finishes, now: Self.editedAt)
        }
        #expect(rows(plan, finishes, on: 24) == Self.four)
        #expect(Week.upNext(plan, finishes, on: 24)?.workoutID == Week.push)
    }

    @Test("A reorder below the top keeps the top next, the rows as dropped")
    func reorderBelowTop() {
        let finishes = [Week.done(Week.pull, 23)]
        // Shown: Legs, Arms, Push, Pull. Pull dragged above Push.
        let dropped = [Week.legs, Self.arms, Week.pull, Week.push]
        let plan = edited(Self.plan) {
            $0.reorder(dropped, finishes: finishes, now: Self.editedAt)
        }
        #expect(rows(plan, finishes, on: 24) == dropped)
    }

    @Test("A workout added goes at the bottom and one taken out leaves the rest where they were")
    func addAndRemove() {
        let finishes = [Week.done(Week.pull, 23)]
        let added = UUID()
        let plan = edited(Self.plan) { $0.add(added, finishes: finishes, now: Self.editedAt) }
        #expect(rows(plan, finishes, on: 24)
            == [Week.legs, Self.arms, Week.push, Week.pull, added])
        let removed = edited(plan) {
            $0.remove(Week.legs, finishes: finishes, now: Self.editedAt)
        }
        #expect(rows(removed, finishes, on: 24) == [Self.arms, Week.push, Week.pull, added])
    }

    @Test("A change on Routine before Shuffle was ever on leaves its first draw as without it")
    func changeLeavesFirstDraw() {
        for seed in UInt64(0) ..< 30 {
            let plan = WeekPlan(trainingDays: Set(1 ... 7), order: Self.four, seed: seed)
            let held = edited(plan) { $0.reorder(Self.four, finishes: [], now: Week.nov(22)) }
            #expect(held.shuffle != nil, "the reorder held nothing")
            let now = Week.nov(23, 7)
            #expect(
                rows(held.choosing(.shuffle, finishes: [], now: now), [], on: 23)
                    == rows(plan.choosing(.shuffle, finishes: [], now: now), [], on: 23),
                "seed \(seed)",
            )
        }
    }

    @Test("Days changed leave the order and what is next alone")
    func daysChanged() {
        let finishes = [Week.done(Week.pull, 23)]
        let plan = edited(Self.plan) { $0.trainingDays = [2, 4] }
        #expect(plan.shuffle == nil)
        #expect(rows(plan, finishes, on: 24) == rows(Self.plan, finishes, on: 24))
    }

    @Test("An add that leaves the top one next lets a finish not read yet move the order on")
    func finishReadAfterAdd() {
        var plan = Week.plan
        plan.add(UUID(), finishes: [], now: Week.nov(23, 19))
        #expect(Week.upNext(plan, [Week.done(Week.push, 23, 18)], on: 24)?.workoutID == Week.pull)
    }

    @Test("A row held on top stays held through a second change, a finish read late or not")
    func holdKeptThroughSecondChange() {
        let before = [Week.done(Week.push, 22)]
        var plan = Week.plan
        plan.reorder([Week.legs, Week.pull, Week.push], finishes: before, now: Week.nov(23, 9))
        plan.reorder([Week.legs, Week.push, Week.pull], finishes: before, now: Week.nov(23, 10))
        // Done before the drag to the top, and read only after it.
        let late = before + [Week.done(Week.legs, 23, 8)]
        #expect(Week.upNext(plan, late, on: 23)?.workoutID == Week.legs)
    }

    @Test("One done twice today is listed once, by its last finish")
    func doneTwiceToday() {
        let finishes = [
            Week.done(Week.push, 23, 8), Week.done(Week.pull, 23, 9), Week.done(Week.push, 23, 10),
        ]
        #expect(WeekPlan.finished(on: Week.nov(23), finishes: finishes, calendar: Week.calendar)
            == [Week.pull, Week.push])
    }
}
