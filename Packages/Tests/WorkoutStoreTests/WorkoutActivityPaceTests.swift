import Foundation
import Testing
@testable import WorkoutRules

@Suite("When the Live Activity's updates go")
struct WorkoutActivityPaceTests {
    private let live = WatchFixture.set.live.0
    private let start = WatchFixture.set.live.1

    private func reading(_ beats: Double, at second: Double) -> HeartRate {
        HeartRate(beatsPerMinute: beats, at: start + second)
    }

    private func update(
        _ reading: HeartRate?,
        of live: LiveWorkout? = nil,
        at second: Double,
    ) throws -> WorkoutActivityUpdate {
        try #require((live ?? self.live).activityUpdate(at: start + second, heartRate: reading))
    }

    @Test("Of a reading every second, one goes every five seconds, always the newest")
    func burst() throws {
        var pace = WorkoutActivityPace()
        var sent: [Double: Int?] = [:]
        for second in stride(from: 0.0, through: 14, by: 1) {
            let next = try update(reading(100 + second, at: second), at: second)
            let due = try #require(pace.due(next, at: start + second))
            if due == start + second {
                pace.send(next, at: due)
                sent[second] = next.state.heartRate
            } else {
                #expect(due == start + (second / 5).rounded(.up) * 5)
            }
        }
        #expect(sent == [0: 100, 5: 105, 10: 110])
    }

    @Test("A workout change goes at once with the newest reading, and the wait starts over")
    func workoutChange() throws {
        var pace = WorkoutActivityPace()
        try pace.send(update(reading(100, at: 0), at: 0), at: start)
        #expect(try pace.due(update(reading(110, at: 2), at: 2), at: start + 2) == start + 5)
        var paused = live
        paused.workoutSession = live.workoutSession.pausing(at: start + 3)
        let change = try update(reading(110, at: 2), of: paused, at: 3)
        #expect(pace.due(change, at: start + 3) == start + 3)
        #expect(change.state.heartRate == 110)
        pace.send(change, at: start + 3)
        let later = try update(reading(120, at: 4), of: paused, at: 4)
        #expect(pace.due(later, at: start + 4) == start + 8)
    }

    @Test("A number going stale during a wait comes off on time, a newer one taking its place")
    func staleDuringWait() throws {
        let old = reading(100, at: 0)
        var pace = WorkoutActivityPace()
        let sentAt = HeartRate.shownFor - 2
        try pace.send(update(old, at: sentAt), at: start + sentAt)
        let newer = try update(reading(110, at: sentAt + 1), at: sentAt + 1)
        #expect(pace.due(newer, at: start + sentAt + 1) == old.stale)
        // With none newer, it goes with nothing in its place.
        let none = try update(old, at: HeartRate.shownFor + 1)
        #expect(none.state.heartRate == nil)
        #expect(pace.due(none, at: old.stale) == old.stale)
    }

    @Test("A first reading waits too, though it brings its line, in a timed set's count as well")
    func firstReading() throws {
        let (timed, now) = WatchFixture.timed.live
        var pace = WorkoutActivityPace()
        try pace.send(#require(timed.activityUpdate(at: now)), at: now)
        let first = HeartRate(beatsPerMinute: 100, at: now + 1)
        let next = try #require(timed.activityUpdate(at: now + 1, heartRate: first))
        #expect(next.state.hadHeartRate)
        #expect(pace.due(next, at: now + 1) == now + 5)
    }

    @Test("What shows already isn't sent again: with a count running, the same number read anew")
    func unchanged() throws {
        let (resting, now) = WatchFixture.resting.live
        var pace = WorkoutActivityPace()
        let first = HeartRate(beatsPerMinute: 100, at: now)
        let second = HeartRate(beatsPerMinute: 100, at: now + 6)
        try pace.send(#require(resting.activityUpdate(at: now, heartRate: first)), at: now)
        let same = try #require(resting.activityUpdate(at: now + 6, heartRate: second))
        #expect(pace.due(same, at: now + 6) == nil)
    }
}
