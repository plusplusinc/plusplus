import Foundation
import Testing
@testable import WorkoutRules

/// The Live Activity's value after a tap changes a rest or pauses a count.
extension WorkoutActivityTests {
    @Test("+15 s moves a rest's end fifteen seconds on, still running")
    func restExtended() throws {
        var (live, now) = WatchFixture.resting.live
        live.workoutSession = live.extendingRest(by: 15, at: now)
        let count = try #require(try Self.state(live, at: now).count)
        #expect(count.kind == .rest)
        #expect(count.runs)
        #expect(abs(count.end.timeIntervalSince(now) - 43) < 0.01)
    }

    @Test("A rest skipped holds the time it had, then gives way to the set up, with no count")
    func restSkipped() throws {
        var (live, now) = WatchFixture.resting.live
        live.workoutSession = live.skippingRest(at: now)
        let held = try Self.state(live, at: now)
        #expect(held.isResting)
        let count = try #require(held.count)
        #expect(count.kind == .rest)
        #expect(!count.runs)
        #expect(try abs(#require(count.held) - 28) < 0.01)
        let change = try #require(live.activityChange(after: now))
        #expect(change.timeIntervalSince(now) < 1)
        let after = try Self.state(live, at: change)
        #expect(!after.isResting)
        #expect(after.count == nil)
        #expect(after.place == .init(word: "Set", number: 2, total: 3))
        #expect(after.bars == [[.done], [.current], [.toDo]])
    }

    @Test("Paused mid-count, a timed set's count holds the seconds it had, however long paused")
    func pausedMidTimedSet() throws {
        var (live, now) = WatchFixture.timed.live
        let left = try #require(live.timedSet)
            .remaining(atClock: live.workoutSession.clock(at: now))
        live.workoutSession = live.workoutSession.pausing(at: now)
        let state = try Self.state(live, at: now + 30)
        #expect(state.isPaused)
        #expect(!state.isResting)
        let count = try #require(state.count)
        #expect(count.kind == .timedSet)
        #expect(!count.runs)
        #expect(try abs(#require(count.held) - left) < 0.01)
        #expect(try Self.state(live, at: now + 90) == state)
    }

    @Test("Paused in \"Start in\", it holds its seconds left and the timed set's count whole")
    func pausedInStartIn() throws {
        var (live, now) = WatchFixture.run(WatchFixture.plankWorkout, sets: 0, then: 0)
        let running = try #require(try Self.state(live, at: now).startInEnd)
        now += 1
        live.workoutSession = live.workoutSession.pausing(at: now)
        let state = try Self.state(live, at: now + 30)
        #expect(state.isPaused)
        let count = try #require(state.count)
        #expect(count.kind == .timedSet)
        #expect(count.held == 60)
        let heldStartIn = try #require(state.heldStartIn)
        #expect(abs(heldStartIn - running.timeIntervalSince(now)) < 0.01)
        #expect(heldStartIn > 0)
    }
}
