import Foundation
import Testing
import WorkoutRules

/// Shuffle's rule, in a week you train every day from Monday Nov 23, 2026 (`RoutineFixture`'s
/// calendar): a deck the seed deals, each workout once a pass, the one just done never first in
/// the next.
@Suite("What Shuffle puts next")
struct SubroutineShuffleTests {
    typealias Week = RoutineFixture

    private static let seven = (0 ..< 7).map { _ in UUID() }
    private static let five = Array(seven.prefix(5))

    /// The plan with `order`, every day chosen, started Nov 23 at 7, on Loop with `seed`.
    private func planned(_ order: [UUID] = five, seed: UInt64) -> Subroutine {
        Subroutine(trainingDays: Set(1 ... 7), order: order, seed: seed)
    }

    /// `planned(_:seed:)` with Shuffle chosen on Nov 23 at 7, `finishes` done.
    private func shuffled(
        _ order: [UUID] = five,
        seed: UInt64 = 7,
        finishes: [WorkoutFinish] = [],
    ) -> Subroutine {
        planned(order, seed: seed).choosing(.shuffle, finishes: finishes, now: Week.nov(23, 7))
    }

    private func coming(
        _ plan: Subroutine,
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

    @Test("Each pass deals every workout exactly once")
    func eachOncePerPass() {
        for size in 1 ... 7 {
            let order = Array(Self.seven.prefix(size))
            for seed in UInt64(0) ..< 30 {
                let listed = coming(shuffled(order, seed: seed), count: size * 6)
                for pass in 0 ..< 6 {
                    let dealt = listed[pass * size ..< (pass + 1) * size]
                    #expect(Set(dealt) == Set(order), "\(size) workouts, seed \(seed)")
                }
                #expect(longestWait(in: listed) <= 2 * size - 1)
            }
        }
    }

    @Test("The one done just before Shuffle is turned on is never first")
    func justDoneNotFirst() {
        for seed in UInt64(0) ..< 60 {
            for first in Self.five {
                let finishes = [Week.done(first, 23)]
                let next = coming(
                    shuffled(seed: seed, finishes: finishes),
                    finishes,
                    on: 24,
                    count: 5,
                )
                #expect(next.first != first, "seed \(seed)")
                #expect(Set(next) == Set(Self.five))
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

    @Test("A workout done out of turn leaves the pass, the rest keeping their order")
    func outOfTurn() {
        for seed in UInt64(0) ..< 30 {
            let plan = shuffled(seed: seed)
            let preview = coming(plan, count: 5)
            let finishes = [Week.done(preview[3], 23)]
            let next = coming(plan, finishes, on: 24, count: 4)
            #expect(next == preview.filter { $0 != preview[3] }, "seed \(seed)")
        }
    }

    @Test("A workout added mid-pass comes in this pass; the pass still deals each once")
    func addedMidPass() {
        for seed in UInt64(0) ..< 30 {
            let plan = shuffled(Array(Self.five.prefix(4)), seed: seed)
            let preview = coming(plan, count: 4)
            let finishes = [Week.done(preview[0], 23)]
            var added = plan
            added.add(Self.five[4], finishes: finishes, now: Week.nov(24, 7))
            let next = coming(added, finishes, on: 24, count: 4)
            #expect(Set(next) == Set(preview.dropFirst()).union([Self.five[4]]), "seed \(seed)")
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
        after.remove(drawn[2], finishes: finishes, now: Week.nov(25, 7))
        let next = coming(after, finishes, on: 25, count: 30)
        #expect(!next.contains(drawn[2]))
        #expect(next.first != drawn[1])
    }

    @Test("Reordering the listed workouts, each done once, changes nothing Shuffle puts next")
    func reordered() {
        let before = shuffled()
        let finishes = done(Array(coming(before, count: 6)), from: 23)
        var after = before
        after.reorder(Self.five.reversed(), finishes: finishes, now: Week.nov(29, 7))
        #expect(coming(after, finishes, on: 29, count: 12) == coming(
            before,
            finishes,
            on: 29,
            count: 12,
        ))
    }

    /// The plan's rows on Nov `day` at 9.
    private func rows(_ plan: Subroutine, _ finishes: [WorkoutFinish] = [], on day: Int = 23)
        -> [UUID]
    {
        plan.rows(finishes: finishes, now: Week.nov(day, 9), calendar: Week.calendar)
    }

    @Test("Loop chosen again goes in the listed order, from the one after the last done")
    func offAgain() {
        var plan = shuffled()
        plan.choose(.loop, finishes: [], now: Week.nov(23, 7))
        #expect(coming(plan, count: 6) == Self.five + [Self.five[0]])
        let finishes = [Week.done(Self.five[2], 23)]
        var after = shuffled(finishes: finishes)
        after.choose(.loop, finishes: finishes, now: Week.nov(24, 7))
        #expect(coming(after, finishes, on: 24, count: 2) == [Self.five[3], Self.five[4]])
    }

    @Test("Each turn-on draws afresh: off and on never lands on the same order twice in a row")
    func eachTurnOnDrawsAfresh() {
        for seed in UInt64(0) ..< 30 {
            for finishes in [[], done([Self.five[1], Self.five[3]], from: 21)] {
                var plan = planned(seed: seed)
                var last: [UUID]?
                for _ in 0 ..< 6 {
                    plan.choose(
                        .shuffle,
                        finishes: finishes,
                        now: Week.nov(23),
                        calendar: Week.calendar,
                    )
                    let shown = rows(plan, finishes)
                    #expect(shown != last, "seed \(seed)")
                    #expect(Set(shown) == Set(Self.five))
                    last = shown
                    plan.choose(
                        .loop,
                        finishes: finishes,
                        now: Week.nov(23),
                        calendar: Week.calendar,
                    )
                }
            }
        }
    }

    @Test("Shuffle's rows run by when each comes up, its next on top")
    func shuffleRows() {
        let plan = shuffled()
        let shown = rows(plan)
        let firsts = coming(plan, count: 28).reduce(into: [UUID]()) { list, id in
            if !list.contains(id) {
                list.append(id)
            }
        }
        #expect(shown == firsts)
        #expect(shown.first == Week.upNext(plan, [], on: 23)?.workoutID)
    }

    @Test("With Shuffle, one done today is at the bottom until the day ends")
    func shuffleDoneTodayAtBottom() {
        let finishes = [Week.done(Self.five[2], 23, 8)]
        let plan = shuffled(finishes: finishes)
        #expect(rows(plan, finishes, on: 23).last == Self.five[2])
        #expect(rows(plan, finishes, on: 23).first != Self.five[2])
    }

    @Test("The outlook reads as the rows, what is up, the schedule, and today's finishes do")
    func outlookReadsAsEach() {
        // One not in the order done today still reads as done today.
        let outside = UUID()
        let finishes = done(Array(Self.five.prefix(3)), from: 20) + [Week.done(outside, 23, 8)]
        let looped = planned(seed: 3)
        for plan in [looped, looped.choosing(.shuffle, finishes: finishes, now: Week.nov(23))] {
            let (now, calendar) = (Week.nov(23), Week.calendar)
            let outlook = plan.outlook(finishes: finishes, now: now, calendar: calendar)
            #expect(outlook.rows == plan.rows(finishes: finishes, now: now, calendar: calendar))
            #expect(outlook.upNext == plan.upNext(finishes: finishes, now: now, calendar: calendar))
            var days: [UUID: Date] = [:]
            let schedule = plan.queue(
                finishes: finishes,
                now: now,
                calendar: calendar,
                count: plan.order.count * 2,
            )
            for queued in schedule where days[queued.workoutID] == nil {
                days[queued.workoutID] = queued.day
            }
            #expect(outlook.days == days)
            #expect(outlook.doneToday == [outside])
        }
    }
}
