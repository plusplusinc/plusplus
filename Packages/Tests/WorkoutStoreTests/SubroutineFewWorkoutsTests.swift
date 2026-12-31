import Foundation
import Testing
import WorkoutRules

/// Shuffle chosen with too few workouts for it: the choice kept, Loop in effect, and the turn made
/// as a workout taken out leaves too few or one added makes enough.
@Suite("Shuffle with fewer than three workouts")
struct SubroutineFewWorkoutsTests {
    typealias Week = RoutineFixture

    /// Three workouts, Shuffle chosen on Monday morning.
    private func shuffled(_ seed: UInt64, _ finishes: [WorkoutFinish] = []) -> Subroutine {
        Subroutine(
            trainingDays: Set(1 ... 7),
            order: [Week.push, Week.pull, Week.legs],
            seed: seed,
        )
        .choosing(.shuffle, finishes: finishes, now: Week.nov(23, 7), calendar: Week.calendar)
    }

    private func rows(
        _ plan: Subroutine,
        _ finishes: [WorkoutFinish] = [],
        on day: Int = 24,
    ) -> [UUID] {
        plan.rows(finishes: finishes, now: Week.nov(day), calendar: Week.calendar)
    }

    @Test("Down to two, they take turns from the one after the last finished, the choice kept")
    func downToTwo() {
        let finishes = [Week.done(Week.pull, 22), Week.done(Week.push, 23)]
        for seed in UInt64(0) ..< 30 {
            var plan = shuffled(seed, [finishes[0]])
            plan.remove(Week.legs, finishes: finishes, now: Week.nov(24, 7))
            #expect(plan.ordering == .shuffle)
            #expect(plan.inEffect == .loop)
            let days = plan.queue(finishes: finishes, now: Week.nov(24), calendar: Week.calendar)
            #expect(days.map(\.workoutID) == [Week.pull, Week.push, Week.pull, Week.push])
        }
    }

    @Test("Down to two as one is no longer saved, the one just done isn't next again")
    func downToTwoUnsaved() {
        let finishes = [Week.done(Week.push, 22)]
        for seed in UInt64(0) ..< 30 {
            let plan = shuffled(seed, finishes).keeping([Week.push, Week.pull])
            #expect(plan.inEffect == .loop)
            #expect(rows(plan, finishes) == [Week.pull, Week.push])
        }
    }

    @Test("With two left, a drag puts the row dropped on top next, until a workout is finished")
    func dragWithTwo() {
        var plan = shuffled(1)
        plan.delete(Week.legs, finishes: [], now: Week.nov(24, 7))
        for order in [[Week.pull, Week.push], [Week.push, Week.pull]] {
            plan.reorder(order, finishes: [], now: Week.nov(24, 8))
            #expect(rows(plan) == order)
        }
        let finishes = [Week.done(Week.push, 24)]
        #expect(rows(plan, finishes, on: 25) == [Week.pull, Week.push])
    }

    @Test("A third brings Shuffle back on a fresh draw, not the rows shown nor its last ones")
    func backToThree() {
        for seed in UInt64(0) ..< 30 {
            var plan = shuffled(seed)
            let last = rows(plan)
            plan.remove(Week.legs, finishes: [], now: Week.nov(24, 7), calendar: Week.calendar)
            let two = rows(plan)
            plan.add(Week.legs, finishes: [], now: Week.nov(24, 8), calendar: Week.calendar)
            #expect(plan.inEffect == .shuffle)
            #expect(Set(rows(plan)) == Set(plan.order))
            #expect(rows(plan) != two + [Week.legs], "seed \(seed)")
            #expect(rows(plan) != last, "seed \(seed)")
        }
    }

    @Test("With Loop chosen, two and a third stay as they show")
    func loopStays() {
        var plan = Week.plan
        plan.remove(Week.push, finishes: [], now: Week.nov(23, 7))
        plan.add(Week.push, finishes: [], now: Week.nov(23, 8))
        #expect(plan.inEffect == .loop)
        #expect(rows(plan) == [Week.pull, Week.legs, Week.push])
    }

    @Test("Stored with Shuffle on and two workouts, as before, they take turns from the first")
    func storedWithTwo() {
        for seed in UInt64(0) ..< 30 {
            let plan = Subroutine(
                trainingDays: Set(1 ... 7),
                order: [Week.push, Week.pull],
                ordering: .shuffle,
                shuffle: .init(seed: seed, round: 1, roundStart: Week.nov(23, 7)),
            )
            // Nothing finished since: the first listed, whatever Shuffle would have picked.
            #expect(rows(plan, [Week.done(Week.push, 21)]) == [Week.push, Week.pull])
            #expect(rows(plan, [Week.done(Week.push, 23)]) == [Week.pull, Week.push])
        }
    }
}
