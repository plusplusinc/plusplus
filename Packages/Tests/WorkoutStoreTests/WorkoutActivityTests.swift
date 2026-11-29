import Foundation
import Testing
@testable import WorkoutStore

/// The Live Activity's value, read from the Watch's fixtures, in US English.
@Suite("Workout activity")
struct WorkoutActivityTests {
    static let locale = Locale(identifier: "en_US")

    static func state(_ live: LiveWorkout, at now: Date) throws -> WorkoutActivityState {
        try #require(live.activityState(at: now, locale: locale))
    }

    static func state(_ fixture: WatchFixture) throws -> WorkoutActivityState {
        let (live, now) = fixture.live
        return try state(live, at: now)
    }

    static func state(_ workout: Workout, sets: Int, then: Double) throws -> WorkoutActivityState {
        let (live, now) = WatchFixture.run(workout, sets: sets, then: then)
        return try state(live, at: now)
    }

    @Test("A set to do names it with its numbers, its bar green, and no count")
    func setToDo() throws {
        let state = try Self.state(.set)
        #expect(state.line == "Barbell bench press")
        #expect(state.figures == "5 reps · 45 lb")
        #expect(state.bars == [[.current], [.toDo], [.toDo]])
        #expect(state.caption == "Set 1 of 3")
        #expect(state.place == "1/3")
        #expect(state.shortFigure == "5")
        #expect(state.shortUnit == "reps")
        #expect(state.count == nil)
        #expect(!state.isResting)
    }

    @Test("Resting names the next set already, with the rest running to its real end")
    func resting() throws {
        let (live, now) = WatchFixture.resting.live
        let state = try Self.state(live, at: now)
        #expect(state.line == "Barbell bench press")
        #expect(state.caption == "Set 2 of 3")
        #expect(state.place == "2/3")
        #expect(state.bars == [[.done], [.toDo], [.toDo]])
        #expect(state.isResting)
        let count = try #require(state.count)
        #expect(count.kind == .rest)
        #expect(count.runs)
        #expect(count.end.timeIntervalSince(count.start) == 60)
        #expect(abs(count.end.timeIntervalSince(now) - 28) < 0.01)
    }

    @Test("A rest's value holds from its start to past 0:00, so the asleep card is right")
    func restNeedsNoUpdate() throws {
        let early = try Self.state(WatchFixture.benchWorkout, sets: 1, then: 2)
        let ranOut = try Self.state(WatchFixture.benchWorkout, sets: 1, then: 60.5)
        #expect(early == ranOut)
    }

    @Test("Before a timed set, its own count holds whole until \"Start in\" ends, then runs")
    func startInBeforeTimedSet() throws {
        let (live, now) = WatchFixture.run(WatchFixture.plankWorkout, sets: 0, then: 0)
        let state = try Self.state(live, at: now)
        #expect(state.line == "Plank")
        #expect(state.figures == "1:00 min")
        #expect(state.shortFigure == "1:00")
        let count = try #require(state.count)
        #expect(count.kind == .timedSet)
        #expect(count.runs)
        #expect(count.end.timeIntervalSince(count.start) == 60)
        let startInEnd = try #require(state.startInEnd)
        #expect(startInEnd > now)
        #expect(count.start.timeIntervalSince(startInEnd) == LiveWorkout.startInHold)
    }

    @Test("A timed set's count runs to its end")
    func timedSet() throws {
        let (live, now) = WatchFixture.timed.live
        let state = try Self.state(live, at: now)
        let count = try #require(state.count)
        #expect(count.kind == .timedSet)
        #expect(count.runs)
        #expect(state.startInEnd == nil)
        let left = try #require(live.timedSet)
            .remaining(atClock: live.workoutSession.clock(at: now))
        #expect(left > 0 && left < 60)
        #expect(abs(count.end.timeIntervalSince(now) - left) < 0.01)
    }

    @Test("Paused mid-rest, the count holds the seconds it had, and the time holds")
    func pausedMidRest() throws {
        let state = try Self.state(.longNamePausedRest)
        #expect(state.isPaused)
        #expect(state.isResting)
        let count = try #require(state.count)
        #expect(!count.runs)
        #expect(count.held == 50)
        #expect(state.heldTime > 0)
    }

    @Test("A set done a side at a time names its side and draws a pair of bars a set")
    func perSide() throws {
        let state = try Self.state(.longName)
        #expect(state.line == "Single-arm dumbbell bench press")
        #expect(state.figures == "8 reps · 30 lb")
        #expect(state.caption == "Set 2 of 3 · Left")
        #expect(state.bars == [[.done, .done], [.current, .toDo], [.toDo, .toDo]])
    }

    @Test("In a superset's round, the caption names the member that follows in it")
    func supersetRound() throws {
        let first = try Self.state(WatchFixture.supersetWorkout, sets: 0, then: 6)
        #expect(first.line == "Push-up")
        #expect(first.caption == "Round 1 of 3 · then Pull-up")
        let second = try Self.state(WatchFixture.supersetWorkout, sets: 1, then: 6)
        #expect(second.line == "Pull-up")
        #expect(second.caption == "Round 1 of 3")
    }

    @Test("After the last set: Finish workout, every bar purple, and no count")
    func lastSet() throws {
        let state = try Self.state(.allLogged)
        #expect(state.line == "Finish workout")
        #expect(state.figures.isEmpty)
        #expect(state.bars == [[.done], [.done], [.done]])
        #expect(state.caption == "Set 3 of 3 done")
        #expect(state.count == nil)
        #expect(state.isFinishing)
    }

    @Test("A finished workout has no activity")
    func finished() {
        let (live, now) = WatchFixture.finished.live
        var ended = live
        ended.workoutSession = live.finishing(at: now)
        #expect(ended.activityState(at: now, locale: Self.locale) == nil)
    }

    @Test("Resting, it next changes as the rest moves on, and from then shows the set up")
    func changesAsRestMovesOn() throws {
        let (live, now) = WatchFixture.resting.live
        let change = try #require(live.activityChange(after: now))
        let rest = try #require(live.rest())
        #expect(change == live.workoutSession.date(ofClock: rest.leaveClock))
        let after = try Self.state(live, at: change)
        #expect(!after.isResting)
        #expect(after.bars == [[.done], [.current], [.toDo]])
    }

    @Test("Paused, or on a set with nothing counting, it changes only when written")
    func noChangeWithoutCount() {
        let (paused, pausedNow) = WatchFixture.longNamePausedRest.live
        #expect(paused.activityChange(after: pausedNow) == nil)
        let (set, setNow) = WatchFixture.set.live
        #expect(set.activityChange(after: setNow) == nil)
    }

    @Test("Its encoded value stays far under ActivityKit's 4 KB")
    func size() throws {
        let state = try Self.state(.longNamePausedRest)
        let data = try JSONEncoder().encode(state)
        #expect(data.count < 1024)
    }
}
