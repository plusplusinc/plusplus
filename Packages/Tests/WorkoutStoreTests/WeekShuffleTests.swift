import Foundation
import Testing
import WorkoutStore

/// Shuffle's rule, in a week you train every day from Monday Nov 23, 2026 (`WeekFixture`'s
/// calendar): each round every workout once, in a drawn order the seed fixes.
@Suite("What Shuffle puts next")
struct WeekShuffleTests {
    typealias Week = WeekFixture

    private static let five = (0 ..< 5).map { _ in UUID() }

    /// The plan with `order`, every day chosen, started Nov 23 at 7, and Shuffle chosen with
    /// `seed` and `finishes` done.
    private func shuffled(
        _ order: [UUID] = five,
        seed: UInt64 = 7,
        finishes: [WorkoutFinish] = [],
    ) -> WeekPlan {
        var plan = WeekPlan(trainingDays: Set(1 ... 7), order: order, startedAt: Week.nov(23, 7))
        plan.choose(.shuffle, finishes: finishes, seed: seed)
        return plan
    }

    private func coming(
        _ plan: WeekPlan,
        _ finishes: [WorkoutFinish] = [],
        on day: Int = 23,
        count: Int,
    ) -> [UUID] {
        plan.queue(finishes: finishes, now: Week.nov(day, 9), calendar: Week.calendar, count: count)
            .map(\.workoutID)
    }

    /// Each of `ids` done in turn, a day apart, from Nov `day`.
    private func done(_ ids: [UUID], from day: Int) -> [WorkoutFinish] {
        ids.enumerated().map { Week.done($1, day + $0) }
    }

    @Test("Each round holds every workout once")
    func everyWorkoutOnceARound() {
        let listed = coming(shuffled(), count: 15)
        for round in stride(from: 0, to: 15, by: 5) {
            #expect(Set(listed[round ..< round + 5]) == Set(Self.five))
        }
    }

    @Test("A round never starts with the workout the last one ended with")
    func noRepeatAcrossTheJoin() {
        for seed in UInt64(0) ..< 200 {
            let order = Array(Self.five.prefix(seed.isMultiple(of: 2) ? 2 : 3))
            let listed = coming(shuffled(order, seed: seed), count: 30)
            #expect(zip(listed, listed.dropFirst()).allSatisfy { $0 != $1 }, "seed \(seed)")
        }
    }

    @Test("The same seed draws the same order, and other seeds draw others")
    func seedFixesTheOrder() {
        let drawn = coming(shuffled(seed: 7), count: 10)
        #expect(coming(shuffled(seed: 7), count: 10) == drawn)
        #expect((8 ..< 12).contains { coming(shuffled(seed: $0), count: 10) != drawn })
    }

    @Test("What the preview shows is what comes up, done in turn")
    func previewComesTrue() {
        let plan = shuffled()
        let preview = coming(plan, count: 12)
        var finishes: [WorkoutFinish] = []
        for (day, id) in zip(23..., preview) {
            #expect(Week.upNext(plan, finishes, on: day)?.workoutID == id)
            finishes.append(Week.done(id, day))
        }
    }

    @Test("A workout done out of turn leaves the round, the rest in the order drawn")
    func outOfTurn() {
        let plan = shuffled()
        let preview = coming(plan, count: 5)
        let finishes = [Week.done(preview[3], 23)]
        #expect(coming(plan, finishes, on: 24, count: 4) == [0, 1, 2, 4].map { preview[$0] })
    }

    @Test("With one workout, every day takes it")
    func oneWorkout() {
        #expect(coming(shuffled([Week.push]), count: 3) == [Week.push, Week.push, Week.push])
    }

    @Test("A workout added mid-round comes in what is left of it, the done ones staying done")
    func addedMidRound() {
        // In the second round, so a first round that was whole stays whole.
        let before = shuffled()
        let finishes = done(Array(coming(before, count: 7)), from: 23)
        let left = Set(Self.five).subtracting(finishes.suffix(2).map(\.workoutID))
        let added = UUID()
        var after = before
        after.add(added)
        after.settleShuffle(from: before, finishes: finishes)
        let next = coming(after, finishes, on: 30, count: 10)
        #expect(Set(next.prefix(4)) == left.union([added]))
        #expect(Set(next[4...].prefix(6)) == Set(Self.five + [added]))
    }

    @Test("A workout removed mid-round leaves it, the rest of the round as drawn")
    func removedMidRound() {
        let before = shuffled()
        let drawn = coming(before, count: 5)
        let finishes = done(Array(drawn.prefix(2)), from: 23)
        var after = before
        after.remove(drawn[3])
        after.settleShuffle(from: before, finishes: finishes)
        #expect(Array(coming(after, finishes, on: 25, count: 2)) == [drawn[2], drawn[4]])
    }

    @Test("Reordering the listed workouts mid-round changes nothing Shuffle puts next")
    func reorderedMidRound() {
        let before = shuffled()
        let finishes = done(Array(coming(before, count: 2)), from: 23)
        var after = before
        after.reorder(Self.five.reversed())
        after.settleShuffle(from: before, finishes: finishes)
        #expect(coming(after, finishes, on: 25, count: 8) == coming(
            before,
            finishes,
            on: 25,
            count: 8,
        ))
    }

    @Test("Shuffle chosen during Loop's round keeps what is done in it")
    func takesOverLoopsRound() {
        var plan = WeekPlan(
            trainingDays: Set(1 ... 7),
            order: Self.five,
            startedAt: Week.nov(23, 7),
        )
        let finishes = done(Array(Self.five.prefix(2)), from: 23)
        plan.choose(.shuffle, finishes: finishes, seed: 7)
        #expect(Set(coming(plan, finishes, on: 25, count: 3)) == Set(Self.five.suffix(3)))
    }

    @Test("Loop chosen again goes in the listed order; Shuffle again carries on its draw")
    func offAndOnAgain() {
        var plan = shuffled()
        let drawn = coming(plan, count: 6)
        plan.choose(.loop, finishes: [], seed: 99)
        #expect(coming(plan, count: 6) == Self.five + [Self.five[0]])
        plan.choose(.shuffle, finishes: [], seed: 99)
        #expect(coming(plan, count: 6) == drawn)
    }
}
