import Foundation
import Testing
@testable import WorkoutStore

/// Where the heart rate stands through a ride held to 120 to 140 beats a minute, whose set begins
/// as the workout's clock reads 0.
@Suite("Heart rate standing")
struct HeartRateStandingTests {
    private static let zones = [
        HeartRateRange(low: nil, high: 119),
        HeartRateRange(low: 120, high: 140),
        HeartRateRange(low: 141, high: nil),
    ]

    private static func at(_ seconds: Double) -> Date {
        TimedSetTests.at(seconds)
    }

    private static func ride(
        _ target: SetTarget = .time(seconds: 1800),
        heartRate: HeartRateTarget = .zone(2),
        sets: Int = 1,
    ) throws -> LiveWorkout {
        var row = try WorkoutExercise.builtIn("Stationary bike ride") { $0.sets = sets }
        row.plan.target = target
        row.plan.heartRateTarget = heartRate
        var live = TimedSetTests.begun(Workout(exercises: [row]))
        live.workoutSession.count?.startClock = 0
        return live
    }

    private static func readings(_ beats: [(Double, Double)]) -> [HeartRate] {
        beats.map { HeartRate(beatsPerMinute: $0.1, at: at($0.0)) }
    }

    private static func standing(
        _ live: LiveWorkout,
        _ beats: [(Double, Double)],
        at seconds: Double,
    ) -> HeartRateStanding? {
        live.heartRateStanding(readings(beats), in: zones, at: at(seconds))
    }

    @Test("Too high comes after 10 s outside, and in range at the first reading back")
    func tooHigh() throws {
        let live = try Self.ride()
        let climbed = [(195.0, 140.0), (200, 144), (205, 144), (210, 145)]
        #expect(Self.standing(live, climbed, at: 209.9) == .reading(beats: 144, .inRange))
        #expect(Self.standing(live, climbed, at: 210) == .reading(beats: 145, .tooHigh))
        let back = climbed + [(215, 140)]
        #expect(Self.standing(live, back, at: 215) == .reading(beats: 140, .inRange))
        // Out again, it waits again.
        let again = back + [(220, 144)]
        #expect(Self.standing(live, again, at: 229) == .reading(beats: 144, .inRange))
        #expect(Self.standing(live, again, at: 230) == .reading(beats: 144, .tooHigh))
    }

    @Test("1 to 3 beats outside neither start a wait nor end what is said")
    func nearTheEdge() throws {
        let live = try Self.ride()
        let near = [(195.0, 140.0)] + stride(from: 200.0, through: 300, by: 5).map { ($0, 143.0) }
        #expect(Self.standing(live, near, at: 300) == .reading(beats: 143, .inRange))
        // One further out, then back near the edge, isn't 10 s of it.
        let spike = near + [(305, 144), (310, 143), (315, 143)]
        #expect(Self.standing(live, spike, at: 320) == .reading(beats: 143, .inRange))

        let high = near + [(305, 144), (310, 144), (315, 144), (320, 141), (325, 143)]
        #expect(Self.standing(live, high, at: 325) == .reading(beats: 143, .tooHigh))
        #expect(Self.standing(live, high + [(330, 140)], at: 330) == .reading(beats: 140, .inRange))

        // Near the low edge as the first 90 s end, though far below it before.
        let climbed = stride(from: 0.0, through: 80, by: 5).map { ($0, 100.0) } + [(85, 117)]
        #expect(Self.standing(live, climbed, at: 95) == .reading(beats: 117, .notReached))
    }

    @Test("Too low stays quiet for each set's first 90 s; too high doesn't")
    func warmingUp() throws {
        let live = try Self.ride()
        let low = stride(from: 0.0, through: 90, by: 5).map { ($0, 100.0) }
        #expect(Self.standing(live, low, at: 89.9) == .reading(beats: 100, .notReached))
        #expect(Self.standing(live, low, at: 90) == .reading(beats: 100, .tooLow))
        #expect(Self.standing(live, [(0, 150)], at: 10) == .reading(beats: 150, .tooHigh))

        // A second set, begun after a rest, warms up again.
        var logged = try TimedSetTests.logged(Self.ride(sets: 2), at: 1800)
        let rest = try #require(logged.rest())
        logged.workoutSession = logged.beginningCount(at: Self.at(rest.leaveClock))
        let began = try #require(logged.setCount?.startClock)
        let steady = stride(from: 1700.0, through: began + 90, by: 5).map { ($0, 100.0) }
        #expect(Self.standing(logged, steady, at: began - 1) == nil)
        #expect(Self.standing(logged, steady, at: began + 89)
            == .reading(beats: 100, .notReached))
        #expect(Self.standing(logged, steady, at: began + 90) == .reading(beats: 100, .tooLow))
    }

    @Test("A pause uses up none of the 90 s, nor of the 10")
    func paused() throws {
        var live = try Self.ride()
        live.workoutSession = live.workoutSession.pausing(at: Self.at(60))
            .resuming(at: Self.at(360))
        let low = stride(from: 0.0, through: 400, by: 5).map { ($0, 100.0) }
        #expect(Self.standing(live, low, at: 389) == .reading(beats: 100, .notReached))
        #expect(Self.standing(live, low, at: 390) == .reading(beats: 100, .tooLow))

        // Too high from 5 s before the pause, so for 5 s more after it.
        let high = [(55.0, 150.0)] + stride(from: 60.0, through: 370, by: 5).map { ($0, 150.0) }
        #expect(Self.standing(live, high, at: 364) == .reading(beats: 150, .notReached))
        #expect(Self.standing(live, high, at: 365) == .reading(beats: 150, .tooHigh))
    }

    @Test("Straight from too low to too high, the 10 s start over")
    func crossing() throws {
        let live = try Self.ride()
        let low = stride(from: 100.0, through: 200, by: 5).map { ($0, 110.0) }
        #expect(Self.standing(live, low, at: 200) == .reading(beats: 110, .tooLow))
        let crossed = low + [(205, 150)]
        #expect(Self.standing(live, crossed, at: 205) == .reading(beats: 150, .notReached))
        #expect(Self.standing(live, crossed, at: 215) == .reading(beats: 150, .tooHigh))
    }

    @Test("A reading older than 30 s is none, and one after that gap starts its own 10 s")
    func stale() throws {
        let live = try Self.ride()
        #expect(Self.standing(live, [], at: 100) == .noReading)
        #expect(Self.standing(live, [(100, 150)], at: 130) == .reading(beats: 150, .tooHigh))
        #expect(Self.standing(live, [(100, 150)], at: 131) == .noReading)
        let back = [(100.0, 150.0), (140, 150)]
        #expect(Self.standing(live, back, at: 149) == .reading(beats: 150, .notReached))
        #expect(Self.standing(live, back, at: 150) == .reading(beats: 150, .tooHigh))
    }

    @Test("Outside before any reading in range is not reached; in range once, it stays until said")
    func notReached() throws {
        let live = try Self.ride()
        let near = [(100.0, 118.0), (105, 119)]
        #expect(Self.standing(live, near, at: 105) == .reading(beats: 119, .notReached))
        let reached = near + [(110, 120)]
        #expect(Self.standing(live, reached, at: 110) == .reading(beats: 120, .inRange))
        // To one side, then straight over to the other, neither said.
        let across = reached + [(115, 119), (120, 141)]
        #expect(Self.standing(live, across, at: 120) == .reading(beats: 141, .inRange))

        // In range in the set before, but not when this one begins.
        var logged = try TimedSetTests.logged(Self.ride(sets: 2), at: 1800)
        let rest = try #require(logged.rest())
        logged.workoutSession = logged.beginningCount(at: Self.at(rest.leaveClock))
        let began = try #require(logged.setCount?.startClock)
        let fell = [(began - 6, 130.0), (began - 1, 115)]
        #expect(Self.standing(logged, fell, at: began + 1) == .reading(beats: 115, .notReached))
    }

    @Test("No target: off, a zone they don't have, or a timed set of 90 s or less")
    func none() throws {
        let high = [(100.0, 150.0)]
        #expect(try Self.standing(Self.ride(heartRate: .off), high, at: 120) == nil)
        #expect(try Self.standing(Self.ride(heartRate: .zone(4)), high, at: 120) == nil)
        #expect(try Self.standing(Self.ride(.time(seconds: 90)), high, at: 80) == nil)
        #expect(try Self.standing(Self.ride(.time(seconds: 91)), high, at: 80) != nil)
        #expect(try Self.standing(Self.ride(.distance(Distance(5, .miles))), high, at: 120)
            == .reading(beats: 150, .tooHigh))
        let own = HeartRateTarget.range(HeartRateRange(low: 100, high: 160))
        let live = try Self.ride(heartRate: own)
        #expect(live.heartRateStanding(Self.readings(high), in: [], at: Self.at(120))
            == .reading(beats: 150, .inRange))
    }

    /// How often a 30-minute ride's place changes, read each second, and how often its readings
    /// cross the edge, one every 5 seconds.
    private static func changes(_ beats: [Double]) throws -> (places: Int, crossings: Int) {
        let live = try ride()
        let all = readings(beats.enumerated().map { (Double($0.offset) * 5, $0.element) })
        let places = (0 ..< 1800).compactMap { second -> HeartRateStanding.Place? in
            let heard = Array(all.prefix(second / 5 + 1))
            guard case let .reading(_, place) = live.heartRateStanding(
                heard,
                in: zones,
                at: at(Double(second)),
            ) else { return nil }
            return place
        }
        let outside = all.map { $0.beats > 140 }
        return (
            zip(places, places.dropFirst()).count { $0 != $1 },
            zip(outside, outside.dropFirst()).count { $0 != $1 },
        )
    }

    /// Repeatable noise, -1 to 1.
    private struct Noise {
        var state: UInt64
        mutating func next() -> Double {
            state = state &* 6_364_136_223_846_793_005 &+ 1_442_695_040_888_963_407
            return Double(state >> 33) / Double(UInt64(1) << 30) - 1
        }
    }

    @Test("A ride along the top edge changes place less often than its readings cross it")
    func alongTheEdge() throws {
        for seed: UInt64 in 1 ... 8 {
            var noise = Noise(state: seed)
            var beats = 140.0
            let ride = (0 ..< 360).map { _ in
                beats += (140 - beats) * 0.15 + noise.next() * 2
                return beats
            }
            let (places, crossings) = try Self.changes(ride)
            // 0 to 9 over these rides, from 42 to 81 crossings; 24 to 37 without the margin.
            #expect(places <= 9, "\(places) of \(crossings), seed \(seed)")
        }
    }
}
