import Foundation
import Testing
import WorkoutStore

/// Shuffle's pass through a change on Routine, in any pass: a workout added takes a place among
/// those still to come, one removed drops out, and the rest keep their order.
@Suite("What Shuffle keeps through an add or a remove")
struct WeekShuffleChangeTests {
    typealias Week = WeekFixture

    /// SplitMix64, so every run walks the same histories.
    private struct Draws: RandomNumberGenerator {
        var state: UInt64

        mutating func next() -> UInt64 {
            state &+= 0x9E37_79B9_7F4A_7C15
            var mixed = state
            mixed = (mixed ^ (mixed >> 30)) &* 0xBF58_476D_1CE4_E5B9
            mixed = (mixed ^ (mixed >> 27)) &* 0x94D0_49BB_1331_11EB
            return mixed ^ (mixed >> 31)
        }
    }

    /// A plan and its finishes, a day apart, with the workouts still to come in the pass as
    /// the plan has shown them: a pass's first deal is read from the plan, and from then on
    /// each finish takes its workout out, one already out changing nothing.
    private struct Walk {
        var plan: WeekPlan
        var finishes: [WorkoutFinish] = []
        var day = 23
        var rest: [UUID]

        init(plan: WeekPlan) {
            self.plan = plan
            rest = []
            rest = coming(plan.order.count)
        }

        func coming(_ count: Int) -> [UUID] {
            plan.queue(
                finishes: finishes,
                now: Week.nov(day, 7),
                calendar: Week.calendar,
                count: count,
            )
            .map(\.workoutID)
        }

        mutating func finish(_ id: UUID) {
            finishes.append(Week.done(id, day))
            day += 1
            rest.removeAll { $0 == id }
            if rest.isEmpty {
                rest = coming(plan.order.count)
            }
        }
    }

    /// `count` ids, the same each run: a workout's id is part of its deal.
    private static func ids(_ count: Int) -> [UUID] {
        (1 ... count)
            .compactMap { UUID(uuidString: "00000000-0000-0000-0000-0000000000\($0 + 10)") }
    }

    @Test("The pass after an add is dealt afresh, not the pass the add came in again")
    func dealtAfreshAfterAdd() {
        let ids = Self.ids(6)
        var repeated = 0
        for seed in UInt64(0) ..< 40 {
            var walk = Walk(plan: WeekPlan(
                trainingDays: Set(1 ... 7),
                order: Array(ids.prefix(5)),
                seed: seed,
            ).choosing(.shuffle, finishes: [], now: Week.nov(23, 6)))
            for _ in 0 ..< 6 {
                walk.finish(walk.rest[0])
            }
            // The second pass, one done; the sixth comes in among the rest.
            let second = walk.coming(walk.rest.count)
            walk.plan.add(ids[5], finishes: walk.finishes, now: Week.nov(walk.day, 7))
            walk.rest = walk.coming(walk.rest.count + 1)
            while walk.rest.count > 1 {
                walk.finish(walk.rest[0])
            }
            walk.finish(walk.rest[0])
            let third = walk.coming(6).filter { $0 != ids[5] }
            if Array(third.suffix(second.count)) == second {
                repeated += 1
            }
        }
        // By chance, about one in 30 of four in a row would read the same.
        #expect(repeated <= 4)
    }

    @Test("A workout done, removed, and added back is not next")
    func addedBackNotNext() {
        let ids = Self.ids(4)
        for seed in UInt64(0) ..< 40 {
            var walk = Walk(
                plan: WeekPlan(trainingDays: Set(1 ... 7), order: ids, seed: seed)
                    .choosing(.shuffle, finishes: [], now: Week.nov(23, 6)),
            )
            walk.finish(walk.rest[0])
            let done = walk.finishes[0].workoutID
            walk.plan.remove(done, finishes: walk.finishes, now: Week.nov(walk.day, 7))
            walk.plan.add(done, finishes: walk.finishes, now: Week.nov(walk.day, 8))
            #expect(walk.coming(1) != [done], "seed \(seed)")
        }
    }

    @Test("Through adds and removes in passes 1 to 5, the rest of the pass keeps its order")
    func changesKeepThePass() {
        var draws = Draws(state: 3)
        // Ids from the draws too: a workout's id is part of its deal.
        let pool = (0 ..< 12).map { _ in
            let (high, low) = (draws.next(), draws.next())
            return withUnsafeBytes(of: (high, low)) { UUID(uuid: $0.load(as: uuid_t.self)) }
        }
        for run in 0 ..< 60 {
            let size = Int.random(in: 3 ... 6, using: &draws)
            var walk = Walk(plan: WeekPlan(
                trainingDays: Set(1 ... 7),
                order: Array(pool.prefix(size)),
                seed: draws.next(),
            ).choosing(.shuffle, finishes: [], now: Week.nov(23, 6)))
            var unused = Array(pool.dropFirst(size))
            // Four finishes between changes, from three to six workouts: about five passes.
            for step in 0 ..< 24 {
                let order = walk.plan.order
                let changes = step > 0 && step.isMultiple(of: 4)
                if changes, !unused.isEmpty, order.count < 3 || Bool.random(using: &draws) {
                    let added = unused.removeFirst()
                    walk.plan.add(added, finishes: walk.finishes, now: Week.nov(walk.day, 7))
                    let next = walk.coming(walk.rest.count + 1)
                    #expect(next.contains(added), "run \(run), step \(step)")
                    #expect(next.filter { $0 != added } == walk.rest, "run \(run), step \(step)")
                    walk.rest = next
                } else if changes, order.count > 2 {
                    let removed = order.randomElement(using: &draws) ?? order[0]
                    walk.plan.remove(removed, finishes: walk.finishes, now: Week.nov(walk.day, 7))
                    unused.append(removed)
                    walk.rest.removeAll { $0 == removed }
                    // The one that ended the last pass may be second in this one: it never
                    // moves up to next, and trades places with the one after it.
                    if walk.rest.count > 1, walk.rest[0] == walk.finishes.last?.workoutID {
                        walk.rest.swapAt(0, 1)
                    }
                    if walk.rest.isEmpty {
                        walk.rest = walk.coming(walk.plan.order.count)
                    }
                    #expect(walk.coming(walk.rest.count) == walk.rest, "run \(run), step \(step)")
                }
                let next = walk.coming(1)[0]
                #expect(next != walk.finishes.last?.workoutID, "run \(run), step \(step)")
                #expect(next == walk.rest[0], "run \(run), step \(step)")
                // Mostly the one next; now and then one out of turn, or one done again.
                let done = Int.random(in: 0 ..< 4, using: &draws) == 0
                    ? walk.plan.order.randomElement(using: &draws) ?? next
                    : next
                walk.finish(done)
            }
        }
    }
}
