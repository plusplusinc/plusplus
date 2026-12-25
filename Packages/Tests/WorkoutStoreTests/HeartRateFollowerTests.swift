import Foundation
import Testing
@testable import WorkoutStore

/// A ride followed second by second, against the rule worked out afresh each time
/// (`HeartRateStandingTests`).
@Suite("Following a ride's heart rate")
struct HeartRateFollowerTests {
    private static let zones = [HeartRateRange(low: 120, high: 140)]

    private static func at(_ seconds: Double) -> Date {
        TimedSetTests.at(seconds)
    }

    private static func ride(sets: Int = 1) throws -> LiveWorkout {
        var row = try WorkoutExercise.builtIn("Stationary bike ride") { $0.sets = sets }
        row.plan.target = .time(seconds: 1800)
        row.plan.heartRateTarget = .zone(1)
        var live = TimedSetTests.begun(Workout(exercises: [row]))
        live.workoutSession.count?.startClock = 0
        return live
    }

    /// In and out of the target on both sides, with a gap past `HeartRate.shownFor`.
    private static let readings = stride(from: 0.0, through: 1200, by: 5)
        .filter { !(500 ... 540).contains($0) }
        .map { HeartRate(beatsPerMinute: 130 + 18 * sin($0 / 47), at: at($0)) }

    @Test("Each reading is heard once, and the standing is the rule's at every second")
    func hearsOnce() throws {
        let live = try Self.ride()
        var follower = HeartRateFollower()
        for second in stride(from: 0.0, through: 1200, by: 1) {
            // A reading comes 2 seconds after it is read.
            let heard = Self.readings.filter { $0.at <= Self.at(second - 2) }
            let now = Self.at(second)
            #expect(
                follower.standing(of: live, heard, in: Self.zones, at: now)
                    == live.heartRateStanding(heard, in: Self.zones, at: now),
                "\(second) s",
            )
        }
        #expect(follower.heard == Self.readings.count { $0.at <= Self.at(1198) })
    }

    @Test("It follows a pause, a missed stretch filled in, a new target, and the next set")
    func startsOver() throws {
        var live = try Self.ride(sets: 2)
        var follower = HeartRateFollower()
        var readings = Self.readings.filter { $0.at < Self.at(200) || $0.at > Self.at(300) }
        func check(_ seconds: ClosedRange<Double>) {
            for second in stride(from: seconds.lowerBound, through: seconds.upperBound, by: 1) {
                let now = Self.at(second)
                // Those after `now` too, which it leaves unheard.
                #expect(
                    follower.standing(of: live, readings, in: Self.zones, at: now)
                        == live.heartRateStanding(readings, in: Self.zones, at: now),
                    "\(second) s",
                )
            }
        }
        check(0 ... 350)
        readings.fillGaps(from: Self.readings)
        check(351 ... 400)
        live.workoutSession = live.workoutSession.pausing(at: Self.at(400))
        check(400 ... 450)
        live.workoutSession = live.workoutSession.resuming(at: Self.at(450))
        check(450 ... 600)
        live.workout.exercises[0].plan.heartRateTarget = .range(HeartRateRange(low: 110, high: 125))
        check(601 ... 700)
        live = try TimedSetTests.logged(live, at: 700)
        let rest = try #require(live.rest())
        live.workoutSession = live.beginningCount(at: Self.at(rest.leaveClock + 50))
        check(701 ... 1200)
    }
}
