import Foundation
import Testing
@testable import WorkoutStore

/// The beat after a tap on "Log early", its key filling before the log is stored: what is drawn
/// and taken through it, and what becomes of the log when something comes between.
@Suite("Log early's beat")
struct WorkoutPhaseEarlyLogTests {
    /// Tapped 12 s into the first plank's 30, on the clock at 22.
    private static let tapped = TimedSetTests.at(22)

    /// A plank of 3 sets counting, `rest` s between them, and the phase tapped on it.
    private static func tappedEarly(rest: Int = 60) throws -> (LiveWorkout, WorkoutPhase) {
        let live = try TimedSetTests.started(TimedSetTests.workout(rest: rest))
        var phase = WorkoutPhase.running
        let set = try #require(live.currentSet)
        let entered = phase.logEarly(set, at: tapped)
        #expect(entered)
        return (live, phase)
    }

    private static func key(
        _ live: LiveWorkout,
        _ phase: WorkoutPhase,
        isScrolledAway: Bool = false,
    ) -> WorkoutKey {
        WorkoutKey(
            stored: live,
            shown: live,
            phase: phase,
            wayBack: isScrolledAway ? .up : nil,
            isScrolledAway: isScrolledAway,
        )
    }

    @Test("Through the beat the set is drawn as it counted, and no tap or count's end does more")
    func takesNothingMore() throws {
        let (live, phase) = try Self.tappedEarly()
        let key = Self.key(live, phase)
        #expect(key.role == .count("Log early"))
        #expect(!key.waitsToStart)
        #expect(phase.isAtRest)
        #expect(phase.hidden.isEmpty)
        #expect(key.tap == .nothing, "A double tap's second")
        #expect(key.countTap(by: 15) == .nothing)
        #expect(key.runOut == .nothing, "Its count ran out as the key filled")
        #expect(Self.key(live, phase, isScrolledAway: true).tap == .nothing)
        var paused = live
        paused.workoutSession = live.workoutSession.pausing(at: TimedSetTests.at(22.1))
        #expect(Self.key(paused, phase).tap == .nothing)
        // A log goes in only once the beat is over.
        var logged = phase
        let set = try #require(live.currentSet)
        let took = logged.log(set, leadingTo: .nextSet, moves: true)
        #expect(!took)
    }

    @Test("The key full, the set takes its log; only a set that is up starts the beat")
    func beginsAndEnds() throws {
        var (live, phase) = try Self.tappedEarly()
        let set = try #require(live.currentSet)
        for other in [WorkoutPhase.idle, .countingIn, .held(set), phase] {
            var tapped = other
            let entered = tapped.logEarly(set, at: Self.tapped)
            #expect(!entered, "\(other)")
            #expect(tapped == other)
        }
        let ended = phase.endEarlyLog()
        #expect(ended)
        #expect(phase == .running)
        let endedAgain = phase.endEarlyLog()
        #expect(!endedAgain)
    }

    @Test("End inside the beat takes it: the set stays drawn up, and the tap stores nothing")
    func endTakesIt() throws {
        var (live, phase) = try Self.tappedEarly()
        let ended = phase.end(live.workoutSession, at: TimedSetTests.at(22.1))
        #expect(ended)
        #expect(phase.endingTookOver == .up)
        #expect(phase.hidden.isEmpty)
        #expect(phase.earlyLogToStore(on: nil, at: TimedSetTests.at(22.1)) == nil)
        let filled = phase.endEarlyLog()
        #expect(!filled)
    }

    @Test("An edit inside the beat leaves it where the screen stays up on a set, else takes it")
    func edits() throws {
        var (live, phase) = try Self.tappedEarly()
        let set = live.currentSet
        let renamed = try TimedSetTests.edited(live) { $0.name = "Core" }
        #expect(TimedSetTests.settled(phase, on: renamed, upOn: set) == nil)
        // Made a reps set, it is in a "Start in" of its own: the count the tap stopped is gone.
        let reps = try TimedSetTests.edited(live) { $0.exercises[0].plan.target = .reps(10) }
        phase = try #require(TimedSetTests.settled(phase, on: reps, upOn: set))
        #expect(phase == .countingIn)
        let filled = phase.endEarlyLog()
        #expect(!filled)
    }

    @Test("Settled at once inside the beat, the log is stored where the workout is at rest")
    func settledAtOnce() throws {
        let (live, phase) = try Self.tappedEarly()
        let now = TimedSetTests.at(22.1)
        let early = try #require(phase.earlyLogToStore(on: live, at: now))
        #expect(early.set == live.currentSet)
        #expect(early.tapped == Self.tapped)
        // The wrist logged the set first, and the workout rests: its log stands alone.
        let logged = try TimedSetTests.logged(live, at: 22.05)
        #expect(phase.earlyLogToStore(on: logged, at: now) == nil)
        #expect(phase.earlyLogToStore(on: nil, at: now) == nil, "Discarded on the wrist")
        #expect(WorkoutPhase.running.earlyLogToStore(on: live, at: now) == nil)
    }
}
