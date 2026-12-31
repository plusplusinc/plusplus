import Foundation
import Testing
@testable import WorkoutRules

/// The key while the workout is paused: Continue, which resumes it, logging, skipping, and
/// extending nothing, ahead of every role but Start and Finish workout; and End beside it, there
/// only while paused.
extension LiveWorkoutKeyTests {
    static func pausedRows(_ on: Seed) -> [Row] {
        [
            Row(
                "Paused on a set: Continue, logging nothing",
                on.key(logged: 0, paused: true),
                says: .continueWorkout,
                taps: .continueWorkout,
            ),
            Row(
                "Paused in a reps set's Start in: Continue, though no key shows while it runs",
                on.key(logged: 0, phase: .countingIn, paused: true),
                says: .continueWorkout,
                taps: .continueWorkout,
            ),
            Row(
                "Paused with the current exercise scrolled away: Continue, not back",
                on.key(logged: 0, wayBack: .down, isScrolledAway: true, paused: true),
                says: .continueWorkout,
                taps: .continueWorkout,
            ),
            Row(
                "Paused in a rest: Continue in the rest's keys' place, which change nothing",
                on.key(
                    logged: 1,
                    phase: resting(on.first, leadingTo: .nextSet, to: .settled),
                    paused: true,
                ),
                says: .continueWorkout,
                taps: .continueWorkout,
            ),
            Row(
                "Paused after the last set: Finish workout, which finishes, with End beside it",
                on.key(logged: 4, paused: true),
                says: .finishPaused,
                taps: .finish,
            ),
            Row(
                "Paused out of a workout: Start",
                on.key(logged: nil, phase: .idle, paused: true),
                says: .start,
                taps: .start,
            ),
        ]
    }

    @Test("Paused, Continue shows where no key would: in Start in and a skipped rest's hold")
    func pausedKeyShows() throws {
        let on = try Seed()
        let startIn = on.key(logged: 0, phase: .countingIn, paused: true)
        #expect(!startIn.waitsToStart, "Start in")
        let rest = Self.resting(on.first, leadingTo: .nextSet, to: .settled)
        let held = on.key(logged: 1, phase: rest, paused: true, skipped: true)
        #expect(held.role == .continueWorkout, "A skipped rest's hold")
        #expect(!held.waitsToStart, "A skipped rest's hold")
    }

    /// What a pause can find the key in, each made running or paused.
    private static func moments(_ on: Seed) throws -> [String: (Bool) -> LiveWorkoutKey] {
        let counting = try TimedSetTests.started(TimedSetTests.workout())
        let within = resting(on.first, leadingTo: .nextSet, to: .settled)
        let between = resting(on.second, leadingTo: on.toRow, to: .settled)
        var held = LiveWorkoutPhase.running
        held.log(on.first, leadingTo: .nextSet, moves: true)
        return [
            "In a set": { on.key(logged: 0, paused: $0) },
            "In Start in": { on.key(logged: 0, phase: .countingIn, paused: $0) },
            "Mid-count": { midCount(counting, paused: $0) },
            "In a rest between sets": { on.key(logged: 1, phase: within, paused: $0) },
            "In a rest between exercises": { on.key(logged: 2, phase: between, paused: $0) },
            "In a skipped rest's hold": {
                on.key(logged: 1, phase: within, paused: $0, skipped: true)
            },
            "A set just logged": { on.key(logged: 1, shown: 0, phase: held, paused: $0) },
            "Scrolled away": {
                on.key(logged: 0, wayBack: .down, isScrolledAway: true, paused: $0)
            },
            "Every set logged": { on.key(logged: 4, paused: $0) },
        ]
    }

    /// The key 5 s into the count of `counting`'s timed set.
    private static func midCount(_ counting: LiveWorkout, paused: Bool) -> LiveWorkoutKey {
        var live = counting
        let now = TimedSetTests.at(15)
        if paused {
            live.workoutSession = live.workoutSession.pausing(at: now)
        }
        return LiveWorkoutKey(
            stored: live,
            shown: live,
            phase: LiveWorkoutPhase(resuming: live, at: now),
            wayBack: nil,
            isScrolledAway: false,
        )
    }

    @Test("End shows, its key up and its tap asking, wherever a pause finds the workout")
    func endShowsPaused() throws {
        for (name, key) in try Self.moments(Seed()) {
            let paused = key(true)
            #expect(paused.role.showsEnd, "\(name): \(paused.role)")
            #expect(!paused.waitsToStart, "\(name): no key shows")
            #expect(paused.end == .end, "\(name)")
        }
    }

    @Test("Running, no End shows, nor does its tap ask anything")
    func noEndRunning() throws {
        for (name, key) in try Self.moments(Seed()) {
            let running = key(false)
            #expect(!running.role.showsEnd, "\(name): \(running.role)")
            #expect(running.end == .nothing, "\(name)")
        }
    }

    /// Reopened, the phase comes from the stored workout alone.
    @Test("End shows after a relaunch while paused: in Start in, a set, a rest, and all done")
    func endShowsRelaunched() throws {
        let on = try Seed()
        for logged in 0 ... 4 {
            let live = on.live(logged: logged, paused: true)
            let key = LiveWorkoutKey(
                stored: live,
                shown: live,
                phase: LiveWorkoutPhase(resuming: live, at: .now),
                wayBack: nil,
                isScrolledAway: false,
            )
            #expect(key.role == (logged == 4 ? .finishPaused : .continueWorkout), "\(logged)")
            #expect(!key.waitsToStart, "\(logged)")
        }
    }

    /// The store has ended the workout, which the list still draws, as under a finish's "++".
    @Test("Ended while paused, the key keeps its words and its End, and neither asks again")
    func endedPausedKeepsKey() throws {
        let on = try Seed()
        let within = Self.resting(on.first, leadingTo: .nextSet, to: .settled)
        let cases: [String: (logged: Int, phase: LiveWorkoutPhase)] = [
            "In a set": (0, .running),
            "In Start in": (0, .countingIn),
            "In a rest": (1, within),
            "Every set logged": (4, .running),
        ]
        for (name, at) in cases {
            let logged = at.logged
            var ending = at.phase
            ending.end(on.live(logged: logged, paused: true).workoutSession)
            // What is drawn as the store lets go of it.
            let key = LiveWorkoutKey(
                stored: nil,
                shown: on.live(logged: logged, paused: true),
                phase: ending,
                wayBack: nil,
                isScrolledAway: false,
            )
            #expect(key.role == (logged == 4 ? .finishPaused : .continueWorkout), "\(name)")
            #expect(!key.waitsToStart, "\(name): the key went")
            #expect(key.end == .nothing, "\(name)")
        }
    }

    /// Where a pause or a resume brings the key in or takes it away, the screen animates it as
    /// "Start in"'s end brings the set's key in; elsewhere the key only changes kind.
    @Test("A pause moves the key only in Start in and a skipped rest's hold, paused or not")
    func pauseMovesKey() throws {
        let on = try Seed()
        let rest = Self.resting(on.first, leadingTo: .nextSet, to: .settled)
        let moves: [String: (Bool) -> LiveWorkoutKey] = [
            "Start in": { on.key(logged: 0, phase: .countingIn, paused: $0) },
            "A skipped rest's hold": {
                on.key(logged: 1, phase: rest, paused: $0, skipped: true)
            },
        ]
        let stays: [String: (Bool) -> LiveWorkoutKey] = [
            "Log set": { on.key(logged: 0, paused: $0) },
            "A rest": { on.key(logged: 1, phase: rest, paused: $0) },
            "Scrolled away": {
                on.key(logged: 1, wayBack: .up, isScrolledAway: true, paused: $0)
            },
        ]
        for paused in [false, true] {
            for (name, key) in moves {
                #expect(key(paused).pauseMovesKey, "\(name), paused: \(paused)")
            }
            for (name, key) in stays {
                #expect(!key(paused).pauseMovesKey, "\(name), paused: \(paused)")
            }
        }
    }
}
