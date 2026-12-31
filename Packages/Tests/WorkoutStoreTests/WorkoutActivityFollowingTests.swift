import Foundation
import Testing
@testable import WorkoutRules

/// Resting before a timed set, the Live Activity carries the set's count as the screen will
/// begin it once the rest moves on, so the card starts it on its own with the app asleep.
extension WorkoutActivityTests {
    /// Bench, one set, then a plank: the rest leads to another exercise, so "Start in" runs
    /// before the plank's count.
    static func benchThenPlank() throws -> Workout {
        try Workout(name: "Mixed", exercises: [
            WorkoutExercise(
                exercise: #require(Exercise.builtIn(id: "barbell-bench-press")),
                plan: ExercisePlan(sets: 1, target: .reps(5), rest: .byHand(seconds: 30)),
            ),
            WorkoutExercise(
                exercise: #require(Exercise.builtIn(id: "plank")),
                plan: ExercisePlan(sets: 2, target: .time(seconds: 45), rest: .byHand(seconds: 30)),
            ),
        ])
    }

    /// The count the screen begins for the set as the rest moves on, at that moment.
    static func begun(_ live: LiveWorkout) throws -> TimedSet {
        let leave = try live.workoutSession.date(ofClock: #require(live.rest()).leaveClock)
        var moved = live
        moved.workoutSession = live.beginningCount(at: leave + 0.05)
        return try #require(moved.timedSet)
    }

    @Test("Resting before a timed set, the set's count runs from where the screen will begin it")
    func restIntoTimedSet() throws {
        let (live, now) = WatchFixture.run(WatchFixture.plankWorkout, sets: 1, then: 5)
        let state = try Self.state(live, at: now)
        #expect(state.count?.kind == .rest)
        let next = try #require(state.nextCount)
        #expect(next.kind == .timedSet)
        #expect(next.runs)
        let begun = try Self.begun(live)
        #expect(next.start == live.workoutSession.date(ofClock: begun.startClock))
        #expect(next.end.timeIntervalSince(next.start) == 60)
        // Another set of the same exercise has no "Start in": the count runs from the move.
        let rest = try #require(live.rest())
        #expect(next.start == live.workoutSession.date(ofClock: rest.leaveClock))
    }

    @Test("Resting before another exercise's timed set, its count starts past \"Start in\"")
    func restIntoStartIn() throws {
        let (live, now) = try WatchFixture.run(Self.benchThenPlank(), sets: 1, then: 5)
        let state = try Self.state(live, at: now)
        let next = try #require(state.nextCount)
        let begun = try Self.begun(live)
        #expect(next.start == live.workoutSession.date(ofClock: begun.startClock))
        #expect(next.end.timeIntervalSince(next.start) == 45)
        let rest = try #require(live.rest())
        let leave = live.workoutSession.date(ofClock: rest.leaveClock)
        #expect(next.start.timeIntervalSince(leave)
            == Double(LiveWorkout.startIn) + LiveWorkout.startInHold)
    }

    @Test("+15 s moves what follows the rest on with it")
    func restIntoTimedSetExtended() throws {
        var (live, now) = WatchFixture.run(WatchFixture.plankWorkout, sets: 1, then: 5)
        let before = try #require(try Self.state(live, at: now).nextCount)
        live.workoutSession = live.extendingRest(by: 15, at: now)
        let after = try #require(try Self.state(live, at: now).nextCount)
        #expect(after.start.timeIntervalSince(before.start) == 15)
        #expect(after.end.timeIntervalSince(before.end) == 15)
        #expect(try after.start == live.workoutSession.date(ofClock: Self.begun(live).startClock))
    }

    @Test("Skipped, what follows runs from the count the skip began")
    func restIntoTimedSetSkipped() throws {
        var (live, now) = try WatchFixture.run(Self.benchThenPlank(), sets: 1, then: 5)
        live.workoutSession = live.skippingRest(at: now)
        let state = try Self.state(live, at: now)
        #expect(state.isResting)
        let next = try #require(state.nextCount)
        let begun = try #require(live.timedSet)
        #expect(next.start == live.workoutSession.date(ofClock: begun.startClock))
        #expect(next.start.timeIntervalSince(now) == LiveWorkout.skipHold + WatchFixture.lead)
    }

    @Test("Paused mid-rest before a timed set, nothing follows, since no date holds")
    func restIntoTimedSetPaused() throws {
        var (live, now) = WatchFixture.run(WatchFixture.plankWorkout, sets: 1, then: 5)
        live.workoutSession = live.workoutSession.pausing(at: now)
        let state = try Self.state(live, at: now + 30)
        #expect(state.isPaused)
        #expect(state.nextCount == nil)
    }

    @Test("Past the rest, with the count not yet begun, it runs on the dates the rest carried")
    func timedSetAfterRestComingUp() throws {
        let (live, now) = try WatchFixture.run(Self.benchThenPlank(), sets: 1, then: 5)
        let resting = try Self.state(live, at: now)
        let rest = try #require(live.rest())
        let past = live.workoutSession.date(ofClock: rest.leaveClock) + 0.5
        let after = try Self.state(live, at: past)
        #expect(!after.isResting)
        #expect(after.count == resting.nextCount)
        #expect(after.startInEnd == nil)
        // Opened long after, the screen begins a fresh "Start in" from then: the count holds
        // whole until it does, rather than one the rest's end began minutes ago.
        let late = try Self.state(live, at: past + 600)
        let held = try #require(late.count)
        #expect(!held.runs)
        #expect(held.held == 45)
    }

    @Test("Resting before a reps set, nothing follows: its numbers are what the card shows")
    func restIntoReps() throws {
        let state = try Self.state(.resting)
        #expect(state.nextCount == nil)
    }
}
