import Foundation
import Testing
import WorkoutRules

/// Shuffle's rows on Routine over many seeds: every workout listed wherever the pass stands, the
/// one next on top, and a first draw that changes what shows.
extension SubroutineShuffleTests {
    private static let order = (0 ..< 5).map { _ in UUID() }

    /// The first `size` of five workouts, every day chosen, on Loop with `seed`.
    private static func plan(_ size: Int, seed: UInt64) -> Subroutine {
        Subroutine(trainingDays: Set(1 ... 7), order: Array(order.prefix(size)), seed: seed)
    }

    /// `outlookReadsAsEach` reads the outlook against the same two passes it is built from.
    @Test("With Shuffle, every workout has a row and a day, wherever the pass stands")
    func everyWorkoutListed() {
        for seed in UInt64(0) ..< 30 {
            let plan = Self.plan(5, seed: seed)
                .choosing(.shuffle, finishes: [], now: Week.nov(20), calendar: Week.calendar)
            var finishes: [WorkoutFinish] = []
            for day in 20 ..< 27 {
                let outlook = plan.outlook(
                    finishes: finishes, now: Week.nov(day), calendar: Week.calendar,
                )
                #expect(Set(outlook.rows) == Set(plan.order), "seed \(seed), day \(day)")
                #expect(Set(outlook.days.keys) == Set(plan.order), "seed \(seed), day \(day)")
                if let next = outlook.upNext?.workoutID {
                    finishes.append(Week.done(next, day))
                }
            }
        }
    }

    @Test("With Shuffle, the one next stays on top though it was done today")
    func nextOnTopThoughDoneToday() {
        for seed in UInt64(0) ..< 30 {
            let plan = Self.plan(3, seed: seed)
                .choosing(.shuffle, finishes: [], now: Week.nov(23, 7), calendar: Week.calendar)
            // The whole pass in one day, so the next pass's first was done today too.
            let finishes = plan.rows(finishes: [], now: Week.nov(23, 7), calendar: Week.calendar)
                .enumerated().map { Week.done($1, 23, 8 + $0) }
            let outlook = plan.outlook(
                finishes: finishes, now: Week.nov(23, 20), calendar: Week.calendar,
            )
            #expect(outlook.rows.first == outlook.upNext?.workoutID, "seed \(seed)")
        }
    }

    @Test("Shuffle's first draw never shows the rows Loop was showing")
    func firstDrawDiffers() {
        let (now, calendar) = (Week.nov(23), Week.calendar)
        for seed in UInt64(0) ..< 30 {
            let loop = Self.plan(3, seed: seed)
            let shuffled = loop.choosing(.shuffle, finishes: [], now: now, calendar: calendar)
            #expect(
                shuffled.rows(finishes: [], now: now, calendar: calendar)
                    != loop.rows(finishes: [], now: now, calendar: calendar),
                "seed \(seed)",
            )
        }
    }
}
