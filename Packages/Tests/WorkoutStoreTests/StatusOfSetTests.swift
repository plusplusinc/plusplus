import Foundation
import Testing
@testable import WorkoutStore

/// The status of the set drawn as current, in the cells the key's own tests can't tell apart: a
/// held log's seconds, "Start in" held full from one running, and a count whose start is still
/// ahead under a phase that says it is up.
@Suite("The status of the drawn set")
struct StatusOfSetTests {
    private static let start = Date(timeIntervalSinceReferenceDate: 1000)

    /// Two planks of 30 s, two sets then one, the first set's "Start in" ending 10 s in.
    private static func live() throws -> LiveWorkout {
        var plank = try WorkoutExercise.builtIn("Plank") { $0.sets = 2 }
        plank.plan.target = .time(seconds: 30)
        var second = try WorkoutExercise.builtIn("Plank") { $0.sets = 1 }
        second.plan.target = .time(seconds: 30)
        let workout = Workout(exercises: [plank, second])
        let workoutSession = WorkoutSession(
            workoutID: workout.id,
            workoutName: "Test",
            startedAt: start,
        )
        var begun = LiveWorkout(workout: workout, workoutSession: workoutSession)
            .beginningCount(at: start)
        begun.count?.startClock = 10
        return LiveWorkout(workout: workout, workoutSession: begun)
    }

    private static func at(_ seconds: Double) -> Date {
        start.addingTimeInterval(seconds)
    }

    private static func statusOfSet(
        _ phase: WorkoutPhase,
        _ live: LiveWorkout,
        shown: LiveWorkout? = nil,
        at seconds: Double,
    ) -> StatusOfSet? {
        phase.statusOfSet(shown: shown ?? live, stored: live, at: at(seconds))
    }

    @Test("A timed set logged and still drawn holds the seconds its log stopped at")
    func loggedHoldsItsCount() throws {
        let live = try Self.live()
        let set = try #require(live.currentSet)
        let row = try #require(live.currentExercise)
        let logged = LiveWorkout(
            workout: live.workout,
            workoutSession: live.logging(set, of: row, at: Self.at(22)),
        )
        let status = Self.statusOfSet(.held(set), logged, shown: logged.hiding([set]), at: 30)
        #expect(status == .logged(LoggedCount(length: 30, done: 12)))
    }

    @Test("At rest in Start in, the stored count runs; with the count gone, Start in holds full")
    func startIn() throws {
        let live = try Self.live()
        let count = try #require(live.setCount)
        #expect(Self.statusOfSet(.countingIn, live, at: 4) == .countingIn(count))
        var dropped = live
        dropped.workoutSession.count = nil
        #expect(Self.statusOfSet(.countingIn, dropped, at: 4) == .comingUp)
    }

    @Test("Up at rest, a count whose start is still ahead is drawn in its Start in, never up")
    func startAheadIsNeverUp() throws {
        let live = try Self.live()
        let count = try #require(live.setCount)
        #expect(Self.statusOfSet(.running, live, at: 4) == .countingIn(count))
        #expect(Self.statusOfSet(.running, live, at: 12) == .doing(live.timedSet))
    }

    @Test("At rest on a timed set with no count begun, nothing of a count is drawn; the key logs")
    func timedWithNoCount() throws {
        var live = try Self.live()
        live.workoutSession.count = nil
        for phase in [WorkoutPhase.running, Self.ended(.running, live)] {
            #expect(Self.statusOfSet(phase, live, at: 4) == nil, "\(phase)")
        }
        let key = WorkoutKey(
            stored: live, shown: live, phase: .running, wayBack: nil, isScrolledAway: false,
        )
        #expect(key.drawnCount == nil)
        #expect(key.role == .log("Log set"))
    }

    /// `phase` with End taken over at 15 s on `live`.
    private static func ended(_ phase: WorkoutPhase, _ live: LiveWorkout) -> WorkoutPhase {
        var ended = phase
        ended.end(live.workoutSession, at: at(15))
        return ended
    }

    @Test("On the way to a reps set with Start in due, Start in holds full; past it, up")
    func comingUp() throws {
        let workout = try Workout(exercises: [WorkoutExercise.builtIn("Push-up") { $0.sets = 2 }])
        let live = LiveWorkout(
            workout: workout,
            workoutSession: WorkoutSession(
                workoutID: workout.id,
                workoutName: "Test",
                startedAt: Self.start,
            ),
        )
        #expect(Self.statusOfSet(.starting(.landed), live, at: 0) == .comingUp)
        let set = try #require(live.currentSet)
        let move = WorkoutPhase.Move(set: set, way: .onward, beat: .shifting)
        #expect(Self.statusOfSet(.movingOn(move), live, at: 0) == .comingUp)
        #expect(Self.statusOfSet(.running, live, at: 0) == .doing(nil))
    }

    @Test("Up at rest on a reps set, a count whose start is still ahead is drawn in its Start in")
    func repsStartAheadIsNeverUp() throws {
        let workout = try Workout(exercises: [WorkoutExercise.builtIn("Push-up") { $0.sets = 2 }])
        let workoutSession = WorkoutSession(
            workoutID: workout.id,
            workoutName: "Test",
            startedAt: Self.start,
        )
        let begun = LiveWorkout(workout: workout, workoutSession: workoutSession)
            .beginningCount(at: Self.start)
        let live = LiveWorkout(workout: workout, workoutSession: begun)
        let count = try #require(live.setCount)
        #expect(Self.statusOfSet(.running, live, at: count.startClock - 1) == .countingIn(count))
        #expect(Self.statusOfSet(.running, live, at: count.startClock + 1) == .doing(nil))
    }

    /// The moment between an edit's write and its settle.
    @Test("Ended up with the count's start still ahead, the set stays in its Start in")
    func endedWithStartAhead() throws {
        let live = try Self.live()
        let count = try #require(live.setCount)
        var phase = WorkoutPhase.running
        let ended = phase.end(live.workoutSession, at: Self.at(5))
        try #require(ended)
        for later in [5.0, 65] {
            let status = phase.statusOfSet(shown: live, stored: nil, at: Self.at(later))
            #expect(status == .countingIn(count), "\(later) s")
        }
    }
}

extension StatusOfSetTests {
    /// `live()` with its first set logged 40 s in, the rest before the second set running, and
    /// a move out of it onto that set, with none due before it.
    private static func outOfRest() throws -> (LiveWorkout, WorkoutPhase) {
        let live = try live()
        let set = try #require(live.currentSet)
        let row = try #require(live.currentExercise)
        let logged = LiveWorkout(
            workout: live.workout,
            workoutSession: live.logging(set, of: row, at: at(40)),
        )
        let next = try #require(logged.currentSet)
        var move = WorkoutPhase.Move(set: next, way: .onward, beat: .shown)
        move.isFromRest = true
        return (logged, .movingOn(move))
    }

    @Test("Out of a rest with no count begun and none due, the set is up")
    func outOfRestWithoutCount() throws {
        let (logged, phase) = try Self.outOfRest()
        let rest = try #require(logged.rest())
        let back = logged.workoutSession.date(ofClock: rest.leaveClock)
        #expect(phase.statusOfSet(shown: logged, stored: logged, at: back) == .doing(nil))
    }

    @Test("Out of a rest an edit took away, the set is up, the count its end began kept apart")
    func outOfRestTakenAway() throws {
        let (logged, phase) = try Self.outOfRest()
        var edited = logged
        edited.workout.exercises[0].plan.rest = .byHand(seconds: 0)
        edited.workoutSession = edited.beginningCount(at: Self.at(50))
        #expect(edited.rest() == nil)
        #expect(edited.timedSet != nil)
        #expect(phase.statusOfSet(shown: edited, stored: edited, at: Self.at(50)) == .doing(nil))
    }

    @Test("A drawn count runs, and stands still where a pause, End, or a Log early tap left it")
    func heldClock() throws {
        let live = try Self.live()
        let paused = live.workoutSession.pausing(at: Self.at(12))
        let running = WorkoutPhase.running
        #expect(running.heldClock(on: live.workoutSession) == nil)
        #expect(running.heldClock(on: paused) == 12)
        #expect(Self.ended(running, live).heldClock(on: live.workoutSession) == 15)
        let set = try #require(live.currentSet)
        var early = running
        early.logEarly(set, at: Self.at(14))
        #expect(early.heldClock(on: live.workoutSession) == 14)
        // Off rest, End leaves no count drawn to hold.
        #expect(Self.ended(.held(set), live).heldClock(on: live.workoutSession) == nil)
    }
}
