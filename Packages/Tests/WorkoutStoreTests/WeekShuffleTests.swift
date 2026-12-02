import Foundation
import Testing
import WorkoutStore

/// Shuffle's rule, in a week you train every day from Monday Nov 23, 2026 (`WeekFixture`'s
/// calendar): a weighted random pick the seed fixes, never the one just done, and none waiting
/// longer than `n + max(1, n / 2)` picks with `n` workouts.
@Suite("What Shuffle puts next")
struct WeekShuffleTests {
    typealias Week = WeekFixture

    private static let seven = (0 ..< 7).map { _ in UUID() }
    private static let five = Array(seven.prefix(5))

    /// The plan with `order`, every day chosen, started Nov 23 at 7, on Loop with `seed`.
    private func planned(_ order: [UUID] = five, seed: UInt64) -> WeekPlan {
        WeekPlan(trainingDays: Set(1 ... 7), order: order, startedAt: Week.nov(23, 7), seed: seed)
    }

    /// `planned(_:seed:)` with Shuffle chosen and `finishes` done.
    private func shuffled(
        _ order: [UUID] = five,
        seed: UInt64 = 7,
        finishes: [WorkoutFinish] = [],
    ) -> WeekPlan {
        planned(order, seed: seed).choosing(.shuffle, finishes: finishes)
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

    /// The longest a workout waits in `listed`: the most picks from one time to its next.
    private func longestWait(in listed: [UUID]) -> Int {
        var last: [UUID: Int] = [:]
        var longest = 0
        for (index, id) in listed.enumerated() {
            if let previous = last[id] {
                longest = max(longest, index - previous)
            }
            last[id] = index
        }
        return longest
    }

    @Test("With two or more, the same workout never comes twice in a row")
    func neverBackToBack() {
        for size in 2 ... 7 {
            for seed in UInt64(0) ..< 30 {
                let listed = coming(
                    shuffled(Array(Self.seven.prefix(size)), seed: seed),
                    count: 120,
                )
                #expect(
                    zip(listed, listed.dropFirst()).allSatisfy { $0 != $1 },
                    "\(size) workouts, seed \(seed)",
                )
            }
        }
    }

    @Test("No workout waits more than n + max(1, n / 2) picks, and every one comes")
    func longestWaitBound() {
        for size in 2 ... 7 {
            let order = Array(Self.seven.prefix(size))
            for seed in UInt64(0) ..< 30 {
                let listed = coming(shuffled(order, seed: seed), count: 300)
                #expect(Set(listed) == Set(order))
                #expect(
                    longestWait(in: listed) <= size + max(1, size / 2),
                    "\(size) workouts, seed \(seed)",
                )
            }
        }
    }

    @Test("With three, one done today comes back within the next four")
    func threeComesBack() {
        let three = Array(Self.five.prefix(3))
        for seed in UInt64(0) ..< 200 {
            for first in three {
                let finishes = [Week.done(first, 23)]
                let next = coming(
                    shuffled(three, seed: seed, finishes: finishes),
                    finishes,
                    on: 24,
                    count: 4,
                )
                #expect(next.contains(first), "seed \(seed)")
            }
        }
    }

    @Test("It is not a fixed cycle: with five, the picks differ from one time around to the next")
    func notACycle() {
        let listed = coming(shuffled(), count: 100)
        #expect(stride(from: 0, to: 90, by: 5).contains { start in
            listed[start ..< start + 5].elementsEqual(listed[start + 5 ..< start + 10]) == false
        })
    }

    @Test("The same seed draws the same schedule, and other seeds draw others")
    func seedFixesTheSchedule() {
        let drawn = coming(shuffled(seed: 7), count: 20)
        #expect(coming(shuffled(seed: 7), count: 20) == drawn)
        #expect((8 ..< 12).contains { coming(shuffled(seed: $0), count: 20) != drawn })
    }

    @Test("What the schedule shows is what comes up, done in turn")
    func previewComesTrue() {
        // Many seeds, so some first pick isn't the first listed, which once moved the waits of
        // the workouts never done.
        for seed in UInt64(0) ..< 40 {
            let plan = shuffled(seed: seed)
            let preview = coming(plan, count: 20)
            var finishes: [WorkoutFinish] = []
            for (day, id) in zip(23..., preview) {
                #expect(Week.upNext(plan, finishes, on: day)?.workoutID == id, "seed \(seed)")
                finishes.append(Week.done(id, day))
            }
        }
    }

    @Test("A workout done out of turn is the one just done: never next, and the rest redraw")
    func outOfTurn() {
        for seed in UInt64(0) ..< 30 {
            let plan = shuffled(seed: seed)
            let preview = coming(plan, count: 5)
            let finishes = [Week.done(preview[3], 23)]
            let next = coming(plan, finishes, on: 24, count: 60)
            #expect(next.first != preview[3], "seed \(seed)")
            #expect(next == coming(plan, finishes, on: 24, count: 60))
            #expect(longestWait(in: [preview[3]] + next) <= 5 + 2, "seed \(seed)")
        }
    }

    @Test("With one workout, every day takes it; with two, they take turns")
    func oneAndTwo() {
        #expect(coming(shuffled([Week.push]), count: 3) == [Week.push, Week.push, Week.push])
        let finishes = [Week.done(Week.push, 23)]
        let two = coming(
            shuffled([Week.push, Week.pull], finishes: finishes),
            finishes,
            on: 24,
            count: 4,
        )
        #expect(two == [Week.pull, Week.push, Week.pull, Week.push])
    }

    @Test("A workout removed never comes again, and the one just done still doesn't come next")
    func removed() {
        let before = shuffled()
        let drawn = coming(before, count: 3)
        let finishes = done(Array(drawn.prefix(2)), from: 23)
        var after = before
        after.remove(drawn[2])
        after.settleShuffle(from: before, finishes: finishes)
        let next = coming(after, finishes, on: 25, count: 30)
        #expect(!next.contains(drawn[2]))
        #expect(next.first != drawn[1])
    }

    @Test("Reordering the listed workouts, each done once, changes nothing Shuffle puts next")
    func reordered() {
        let before = shuffled()
        let finishes = done(Array(coming(before, count: 6)), from: 23)
        var after = before
        after.reorder(Self.five.reversed())
        after.settleShuffle(from: before, finishes: finishes)
        #expect(coming(after, finishes, on: 29, count: 12) == coming(
            before,
            finishes,
            on: 29,
            count: 12,
        ))
    }

    @Test("Loop chosen again goes in the listed order; Shuffle again carries on its draw")
    func offAndOnAgain() {
        var plan = shuffled()
        let drawn = coming(plan, count: 6)
        plan.choose(.loop, finishes: [])
        #expect(coming(plan, count: 6) == Self.five + [Self.five[0]])
        plan.choose(.shuffle, finishes: [])
        #expect(coming(plan, count: 6) == drawn)
    }

    /// Five workouts, every day trained from Nov 23, and the plan on `first`, with `done`
    /// finished a day apart from Nov 23 and asked on the day after the last; or with `missed`,
    /// asked two days later, so the one up has been up since a day already gone.
    private func upKept(
        from first: WeekPlan.Ordering,
        done count: Int,
        missed: Bool,
        seed: UInt64,
    ) {
        var plan = planned(seed: seed)
        if first == .shuffle {
            plan.choose(.shuffle, finishes: [])
        }
        var finishes: [WorkoutFinish] = []
        for day in 23 ..< 23 + count {
            let next = Week.upNext(plan, finishes, on: day)?.workoutID ?? Self.five[0]
            finishes.append(Week.done(next, day))
        }
        let day = 23 + count + (missed ? 2 : 0)
        let up = Week.upNext(plan, finishes, on: day)
        let other: WeekPlan.Ordering = first == .loop ? .shuffle : .loop
        var chosen = plan
        chosen.choose(other, finishes: finishes)
        #expect(Week.upNext(chosen, finishes, on: day) == up, "seed \(seed), \(count) done")
        // And back again, still the same one up.
        chosen.choose(first, finishes: finishes)
        #expect(Week.upNext(chosen, finishes, on: day) == up, "seed \(seed), back")
    }

    @Test(
        "Choosing either ordering keeps the workout up, some done or one missed",
        arguments: [WeekPlan.Ordering.loop, .shuffle],
    )
    func choosingKeepsWhatIsUp(from first: WeekPlan.Ordering) {
        for seed in UInt64(0) ..< 40 {
            for count in [0, 2, 3, 7] {
                upKept(from: first, done: count, missed: false, seed: seed)
                upKept(from: first, done: count, missed: true, seed: seed)
            }
        }
    }

    @Test("A workout done out of Loop's order, then Shuffle chosen, keeps the one up first")
    func outOfOrderThenShuffle() {
        var plan = planned(seed: 3)
        let finishes = [Week.done(Self.five[1], 23), Week.done(Self.five[0], 24)]
        let up = Week.upNext(plan, finishes, on: 25)
        #expect(up?.workoutID == Self.five[1])
        plan.choose(.shuffle, finishes: finishes)
        #expect(Week.upNext(plan, finishes, on: 25) == up)
    }

    @Test("With three, the second done first in Loop, Shuffle chosen keeps the third up")
    func neverDoneDoesNotJumpTheOneUp() {
        // The first listed, never done, counts as waited on just longer than the second, not
        // since before every finish, so it doesn't take the place of Loop's next.
        let three = Array(Self.five.prefix(3))
        for seed in UInt64(0) ..< 40 {
            for doneCount in 1 ... 3 {
                let finishes = done(Array(repeating: three[1], count: doneCount), from: 23)
                let plan = shuffled(three, seed: seed, finishes: finishes)
                let day = 23 + doneCount
                #expect(Week.upNext(plan, finishes, on: day)?.workoutID == three[2], "seed \(seed)")
            }
        }
    }

    @Test("Loop chosen from Shuffle carries on down the list from the one Shuffle had up")
    func loopCarriesOnFromShufflesNext() throws {
        let plan = shuffled(seed: 5)
        let drawn = coming(plan, count: 3)
        let finishes = [Week.done(drawn[0], 23)]
        var loop = plan
        loop.choose(.loop, finishes: finishes)
        let up = try #require(Week.upNext(loop, finishes, on: 24)?.workoutID)
        #expect(up == drawn[1])
        let index = try #require(Self.five.firstIndex(of: up))
        let listed = (0 ..< 5).map { Self.five[(index + $0) % 5] }
        #expect(coming(loop, finishes, on: 24, count: 5) == listed)
    }
}
