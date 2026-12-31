import Foundation
import Testing
@testable import WorkoutRules

/// The beat after a tap on "Log early", its log stored and its key filling: what is drawn and
/// taken through it, and what follows. That its log is kept, whatever comes, is
/// `AppSessionEarlyLogTests`'.
@Suite("Log early's beat")
struct LiveWorkoutPhaseEarlyLogTests {
    /// Tapped 12 s into the first plank's 30, on the clock at 22: the workout with that log, and
    /// the phase tapped on it.
    private static func tappedEarly() throws -> (LiveWorkout, LiveWorkoutPhase) {
        let live = try TimedSetTests.started(TimedSetTests.workout(rest: 60))
        let set = try #require(live.currentSet)
        let logged = try TimedSetTests.logged(live, at: 22)
        return (logged, .loggingEarly(set))
    }

    private static func key(
        _ stored: LiveWorkout?,
        drawing shown: LiveWorkout,
        _ phase: LiveWorkoutPhase,
        isScrolledAway: Bool = false,
    ) -> LiveWorkoutKey {
        LiveWorkoutKey(
            stored: stored,
            shown: shown,
            phase: phase,
            wayBack: isScrolledAway ? .up : nil,
            isScrolledAway: isScrolledAway,
        )
    }

    @Test("Through the beat the set is drawn stopped at the tap, and no tap or count does more")
    func takesNothingMore() throws {
        let (live, phase) = try Self.tappedEarly()
        let set = try #require(phase.loggedEarly)
        let shown = live.hiding(phase.hidden)
        #expect(shown.currentSet == set, "Still drawn as the set to do")
        let key = Self.key(live, drawing: shown, phase)
        #expect(key.role == .count("Log early"))
        #expect(!key.waitsToStart)
        #expect(key.statusOfSet == .logged(LoggedCount(length: 30, done: 12)))
        #expect(!phase.isAtRest, "No watch, and an edit leaves the count due to the landing")
        #expect(key.tap == .nothing, "A double tap's second")
        #expect(key.countTap(by: 15) == .nothing)
        #expect(key.runOut == .nothing)
        #expect(Self.key(live, drawing: shown, phase, isScrolledAway: true).tap == .nothing)
        var paused = live
        paused.workoutSession = live.workoutSession.pausing(at: TimedSetTests.at(22.1))
        #expect(Self.key(paused, drawing: shown, phase).tap == .nothing)
    }

    @Test("The key full, its own set's log shows as any other")
    func shows() throws {
        var (live, phase) = try Self.tappedEarly()
        let set = try #require(phase.loggedEarly)
        let other = try #require(live.currentSet)
        let wrong = phase.log(other, leadingTo: .nextSet, moves: true)
        #expect(!wrong)
        let entered = phase.log(set, leadingTo: .nextSet, rests: true, moves: true)
        #expect(entered)
        #expect(phase.resting?.set == set)
        #expect(phase.hidden == [set])
    }

    @Test("End inside the beat keeps the set as drawn, its key still Log early, till it goes")
    func endTakesIt() throws {
        var (live, phase) = try Self.tappedEarly()
        let set = try #require(phase.loggedEarly)
        let ended = phase.end(live.workoutSession, at: TimedSetTests.at(22.1))
        #expect(ended)
        #expect(phase.hidden == [set])
        let shown = live.hiding(phase.hidden)
        let key = Self.key(nil, drawing: shown, phase)
        #expect(key.role == .count("Log early"))
        #expect(!key.waitsToStart)
        #expect(key.statusOfSet == .logged(LoggedCount(length: 30, done: 12)))
        // Nothing of the beat plays after it.
        let logged = phase.log(set, leadingTo: .nextSet, moves: true)
        #expect(!logged)
    }
}
