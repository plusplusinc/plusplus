import Foundation
import Testing
@testable import WorkoutStore

/// End's dialog holds the workout from the tap (`EndAsk`): what was counting stands still, runs
/// on from there on backing out, and a Finish ends it as of the tap.
@Suite("End's dialog open")
struct EndAskTests {
    private typealias Timed = TimedSetTests

    /// `live` with End tapped at `seconds`, and the ask.
    private static func asking(
        _ live: LiveWorkout,
        at seconds: Double,
    ) throws -> (LiveWorkout, EndAsk) {
        let ask = try #require(EndAsk(on: live.workoutSession, at: Timed.at(seconds)))
        guard ask.pauses else { return (live, ask) }
        return try (#require(live.handling(.did(.pause), at: Timed.at(seconds))), ask)
    }

    /// `live` after the dialog went unanswered at `seconds`.
    private static func backingOut(
        _ live: LiveWorkout,
        _ ask: EndAsk,
        at seconds: Double,
    ) throws -> LiveWorkout {
        guard ask.holds(live.workoutSession) else { return live }
        return try #require(live.handling(.did(.resume), at: Timed.at(seconds)))
    }

    private static func finishing(
        _ live: LiveWorkout,
        _ ask: EndAsk,
        at seconds: Double,
    ) throws -> WorkoutSession {
        let date = ask.finish(of: live.workoutSession, at: Timed.at(seconds))
        return try #require(live.handling(.did(.finish), at: date)?.workoutSession)
    }

    @Test("A timed set's count stands still past its end, unlogged, and runs on from there")
    func countHolds() throws {
        // Its 30 s begin at 10 on the clock.
        let (held, ask) = try Self.asking(Timed.started(Timed.workout()), at: 20)
        #expect(held.nextChange(after: Timed.at(20)) == nil)
        #expect(held.catchingUp(at: Timed.at(100))?.workoutSession.sets.isEmpty != false)
        let on = try Self.backingOut(held, ask, at: 100)
        #expect(on.workoutSession.sets.isEmpty)
        let timed = try #require(on.timedSet)
        #expect(timed.remaining(atClock: on.workoutSession.clock(at: Timed.at(100))) == 20)
        #expect(on.nextChange(after: Timed.at(100)) == Timed.at(120))
    }

    @Test("A rest stands still past its end, and has the time it had left")
    func restHolds() throws {
        let resting = try Timed.logged(Timed.started(Timed.workout(rest: 60)), at: 20)
        let (held, ask) = try Self.asking(resting, at: 30)
        let on = try Self.backingOut(held, ask, at: 500)
        guard case let .resting(rest) = on.situation(at: Timed.at(500)) else {
            Issue.record("The rest ended behind the dialog")
            return
        }
        #expect(rest.shownLeft(atClock: on.workoutSession.clock(at: Timed.at(500))) == 50)
    }

    @Test("A Finish asked during \"Start in\" logs nothing and begins no count")
    func startInHolds() throws {
        let (held, ask) = try Self.asking(Timed.begun(Timed.workout()), at: 1)
        #expect(held.countStage(at: Timed.at(60)) == .startIn)
        let finished = try Self.finishing(held, ask, at: 60)
        #expect(finished.sets.isEmpty)
        #expect(finished.count == nil)
    }

    @Test("""
    A Finish ten seconds after the tap ends the workout at the tap, with the count's time done \
    then and no pause kept
    """)
    func finishEndsAtTap() throws {
        let (held, ask) = try Self.asking(Timed.started(Timed.workout()), at: 25)
        let finished = try Self.finishing(held, ask, at: 35)
        #expect(finished.endedAt == Timed.at(25))
        #expect(finished.elapsed(at: Timed.at(900)) == .seconds(25))
        #expect(finished.sets.map(\.numbers.target) == [.time(seconds: 15)])
        #expect(finished.sets.first?.loggedAt == Timed.at(25))
        #expect(finished.pauses.isEmpty)
        #expect(finished.healthWithheld == nil)
    }

    @Test("Asked while paused, backing out leaves it paused where it was; a Finish ends at the tap")
    func pausedStaysPaused() throws {
        let paused = try #require(Timed.started(Timed.workout())
            .handling(.did(.pause), at: Timed.at(15)))
        let (held, ask) = try Self.asking(paused, at: 40)
        #expect(try Self.backingOut(held, ask, at: 60) == paused)
        let finished = try Self.finishing(held, ask, at: 60)
        #expect(finished.endedAt == Timed.at(40))
        #expect(finished.elapsed(at: Timed.at(900)) == .seconds(15))
    }

    @Test("""
    Continued on the other device behind the dialog, backing out changes nothing, even paused \
    again, and a Finish ends when it is tapped
    """)
    func continuedElsewhere() throws {
        let (held, ask) = try Self.asking(Timed.started(Timed.workout()), at: 12)
        let running = try #require(held.handling(.did(.resume), at: Timed.at(14)))
        #expect(!ask.holds(running.workoutSession))
        #expect(ask.finish(of: running.workoutSession, at: Timed.at(30)) == Timed.at(30))
        let again = running.workoutSession.pausing(at: Timed.at(20))
        #expect(!ask.holds(again))
        #expect(ask.finish(of: again, at: Timed.at(30)) == Timed.at(30))
    }

    @Test("An ask is its workout's alone, and there is none with no workout in progress")
    func ownWorkoutOnly() throws {
        let (held, ask) = try Self.asking(Timed.started(Timed.workout()), at: 12)
        let other = try Timed.started(Timed.workout()).workoutSession.pausing(at: Timed.at(12))
        #expect(!ask.holds(other))
        #expect(ask.finish(of: other, at: Timed.at(30)) == Timed.at(30))
        #expect(!ask.holds(nil))
        #expect(EndAsk(on: nil, at: Timed.at(12)) == nil)
        let finished = try Self.finishing(held, ask, at: 30)
        #expect(EndAsk(on: finished, at: Timed.at(40)) == nil)
    }
}
