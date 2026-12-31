import Foundation
import Testing
@testable import WorkoutRules

/// What the Live Activity draws once its content is stale, with the app asleep.
extension WorkoutActivityTests {
    @Test("A rest run out before a set of reps puts the set up, with no count")
    func drawnPastRest() throws {
        let state = try Self.state(.resting)
        #expect(state.drawn(isStale: false) == state)
        let drawn = state.drawn(isStale: true)
        #expect(!drawn.isResting)
        #expect(drawn.count == nil)
        #expect(drawn.bars == [[.done], [.current], [.toDo]])
        #expect(drawn.figures == state.figures)
        #expect(drawn.next == state.nextOnceUp)
        #expect(drawn.next != state.next)
    }

    @Test("A rest run out before another exercise's timed set names it, its count running")
    func drawnPastRestIntoTimedSet() throws {
        let state = try Self.state(Self.benchThenPlank(), sets: 1, then: 5)
        #expect(state.isRestBeforeExercise)
        let drawn = state.drawn(isStale: true)
        #expect(!drawn.isRestBeforeExercise)
        #expect(drawn.line == "Plank")
        #expect(drawn.count == state.nextCount)
        #expect(drawn.count?.runs == true)
        #expect(drawn.bars == [[.current], [.toDo]])
    }

    @Test("A timed set run out reads as its log leaves it")
    func drawnPastTimedSet() throws {
        let (live, now) = WatchFixture.timed.live
        let state = try Self.state(live, at: now)
        let end = try #require(state.count?.end)
        #expect(try state.drawn(isStale: true) == Self.state(live, at: end + 0.001).withoutEnding)
    }

    @Test("\"Start in\" run out goes, the set's count staying")
    func drawnPastStartIn() throws {
        let state = try Self.state(WatchFixture.plankWorkout, sets: 0, then: 0)
        #expect(state.startInEnd != nil)
        let drawn = state.drawn(isStale: true)
        #expect(drawn.startInEnd == nil)
        #expect(drawn.count == state.count)
    }

    /// A locked phone kept "Start in 0:00" beside a set of reps for about two minutes.
    @Test("The app stays awake while \"Start in\" runs, and not paused or once the set begins")
    func holdsAppAwake() throws {
        let workout = try Workout(exercises: [.builtIn("Push-up") { $0.sets = 2 }])
        for workout in [workout, WatchFixture.plankWorkout] {
            var (live, now) = WatchFixture.run(workout, sets: 0, then: 0)
            live.workoutSession = live.beginningCount(at: now)
            let read = HeartRate(beatsPerMinute: 124, at: now)
            let update = try #require(live.activityUpdate(at: now, heartRate: read))
            #expect(update.holdsAppAwake)
            let change = try #require(update.change)
            #expect(change.timeIntervalSince(now) <= 11)
            #expect(try !#require(live.activityUpdate(at: change + 0.05)).holdsAppAwake)
            live.workoutSession = live.workoutSession.pausing(at: now + 2)
            let paused = try #require(live.activityUpdate(at: now + 2, heartRate: read))
            #expect(paused.wake != nil, "The heart rate still goes stale")
            #expect(!paused.holdsAppAwake)
        }
        let (resting, now) = WatchFixture.resting.live
        #expect(try !#require(resting.activityUpdate(at: now)).holdsAppAwake)
    }

    @Test("Paused, a stale value is drawn as it is")
    func drawnPaused() throws {
        var (live, now) = WatchFixture.resting.live
        live.workoutSession = live.workoutSession.pausing(at: now)
        let state = try Self.state(live, at: now)
        #expect(state.drawn(isStale: true) == state)
    }

    @Test("Past a stale date a heart rate is gone, and with nothing due, only it")
    func drawnWithHeartRate() throws {
        var (paused, now) = WatchFixture.resting.live
        paused.workoutSession = paused.workoutSession.pausing(at: now)
        for state in try [
            Self.state(paused, at: now),
            Self.state(.set),
        ] {
            var beating = state
            beating.heartRate = 124
            #expect(beating.drawn(isStale: false) == beating)
            #expect(beating.drawn(isStale: true) == state)
        }
        var resting = try Self.state(.resting)
        resting.heartRate = 124
        #expect(resting.drawn(isStale: true).heartRate == nil)
    }
}

extension WorkoutActivityState {
    /// Without what follows its own count, which the value a count carries leaves out.
    fileprivate var withoutEnding: Self {
        var state = self
        state.whenCountEnds = []
        return state
    }
}
