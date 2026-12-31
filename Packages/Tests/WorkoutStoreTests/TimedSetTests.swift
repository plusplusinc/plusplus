import Foundation
import Testing
@testable import WorkoutRules

/// A timed set's count on the workout's clock: when it begins, "Start in", the time done at a
/// log, +15 s, the rest after it, and a count that ran out while the app was away.
@Suite("Timed set")
struct TimedSetTests {
    static let start = Date(timeIntervalSinceReferenceDate: 1000)
    /// From a count's "Start in" to its set's start: its length and its hold at 0:00.
    static let lead = Double(LiveWorkout.startIn) + LiveWorkout.startInHold
    /// The same with the exercise already set up: a set's other side, or its next set begun with
    /// no rest just over.
    static let sameExerciseLead = Double(LiveWorkout.startInSides) + LiveWorkout.startInHold

    /// `start` plus `seconds`.
    static func at(_ seconds: Double) -> Date {
        start.addingTimeInterval(seconds)
    }

    /// A plank, 3 × 30 s resting `rest` s between sets, then a side plank, 1 × 20 s per side,
    /// then push-ups.
    static func workout(rest: Int = 0) throws -> Workout {
        var plank = try WorkoutExercise.builtIn("Plank") { $0.sets = 3 }
        plank.plan.target = .time(seconds: 30)
        plank.setRest(rest)
        var side = try WorkoutExercise.builtIn("Side plank") { $0.sets = 1 }
        side.plan.target = .time(seconds: 20)
        side.setRest(0)
        let push = try WorkoutExercise.builtIn("Push-up") { $0.sets = 1 }
        return Workout(exercises: [plank, side, push])
    }

    /// `workout` as Start begins it, at `start`, with its first count's start put at 10 on the
    /// clock, whatever "Start in" is: the tests of a count's own arithmetic read one timeline,
    /// and `startIn()` checks the lead Start begins.
    static func started(_ workout: Workout) -> LiveWorkout {
        var begun = begun(workout)
        begun.workoutSession.count?.startClock = 10
        return begun
    }

    /// `workout` as Start begins it, at `start`, its first count as `beginningCount` begins it.
    static func begun(_ workout: Workout) -> LiveWorkout {
        let workoutSession = WorkoutSession(
            workoutID: workout.id,
            workoutName: "Test",
            startedAt: start,
        )
        let begun = LiveWorkout(workout: workout, workoutSession: workoutSession)
            .beginningCount(at: start)
        return LiveWorkout(workout: workout, workoutSession: begun)
    }

    /// `live` with its current set logged at `seconds`.
    static func logged(_ live: LiveWorkout, at seconds: Double) throws -> LiveWorkout {
        let set = try #require(live.currentSet)
        let row = try #require(live.currentExercise)
        return LiveWorkout(
            workout: live.workout,
            workoutSession: live.logging(set, of: row, at: at(seconds)),
        )
    }

    @Test("Start on a plank begins a count Start in and its 0:00 hold ahead; then 30 s left")
    func startIn() throws {
        let live = try Self.begun(Self.workout())
        let timed = try #require(live.timedSet)
        let lead = Self.lead
        #expect(timed.startClock == lead)
        // "Start in" reads 0:00 its hold ahead of the set, which hasn't begun.
        let zero = lead - LiveWorkout.startInHold
        #expect(timed.startIn(atClock: zero) == LiveWorkout.startInHold)
        #expect(live.countStage(at: Self.at(zero)) == .startIn)
        #expect(live.countStage(at: Self.at(lead - 2)) == .startIn)
        #expect(timed.startIn(atClock: lead - 2) == 2)
        #expect(live.countStage(at: Self.at(lead)) == .counting)
        #expect(timed.remaining(atClock: lead) == 30)
    }

    @Test("At zero the set logs its full time, its clock the count's end, however late")
    func runOut() throws {
        let live = try Self.started(Self.workout(rest: 60))
        let after = try Self.logged(live, at: 45)
        let set = try #require(after.workoutSession.sets.first)
        #expect(set.numbers.target == .time(seconds: 30))
        #expect(set.plannedNumbers.target == .time(seconds: 30))
        #expect(set.clockWhenLogged == 40)
        #expect(after.rest()?.startClock == 40)
        // The rest still runs: no count begins.
        #expect(after.workoutSession.count == nil)
    }

    @Test("A log with 17 to 18 s left stores 12 done of 30")
    func earlyLog() throws {
        let live = try Self.started(Self.workout())
        let after = try Self.logged(live, at: 10 + 12.5)
        #expect(after.workoutSession.sets.first?.numbers.target == .time(seconds: 12))
        // The rest after it begins on the clock's whole second at the log, never ahead of it,
        // so it turns over with the workout's time.
        #expect(after.workoutSession.sets.first?.clockWhenLogged == 22)
    }

    @Test("+15 s adds to this set only, never during Start in or once over")
    func extend() throws {
        let live = try Self.started(Self.workout())
        #expect(live.extendingCount(by: 15, at: Self.at(5)) == live.workoutSession)
        let extended = LiveWorkout(
            workout: live.workout,
            workoutSession: live.extendingCount(by: 15, at: Self.at(30)),
        )
        #expect(extended.timedSet?.length == 45)
        #expect(extended.timedSet?.remaining(atClock: 30) == 25)
        #expect(extended.extendingCount(by: 15, at: Self.at(55)) == extended.workoutSession)
        let after = try Self.logged(extended, at: 55)
        #expect(after.workoutSession.sets.first?.numbers.target == .time(seconds: 45))
        #expect(after.workoutSession.sets.first?.timeAdded == 15)
        #expect(Self.landed(after, at: 56).timedSet?.length == 30)
    }

    /// `live` as the screen lands on its current set at `seconds`, beginning its count.
    static func landed(_ live: LiveWorkout, at seconds: Double) -> LiveWorkout {
        LiveWorkout(workout: live.workout, workoutSession: live.beginningCount(at: at(seconds)))
    }

    @Test("A log begins no count: with no rest before it, Start in begins as the screen lands")
    func startInAtLanding() throws {
        let live = try Self.started(Self.workout())
        let after = try Self.logged(live, at: 40)
        #expect(after.workoutSession.count == nil)
        // Landed 0.75 s after the log: its Start in is all from there, on the clock's nearest
        // whole second, so it turns over with the workout's time.
        let lead = Self.sameExerciseLead
        let landed = Self.landed(after, at: 40.75)
        #expect(landed.timedSet?.startClock == 41 + lead)
        #expect(Self.landed(after, at: 41.4).timedSet?.startClock == 41 + lead)
    }

    @Test("A rest that just moved on starts the count there; while it runs or holds, none begins")
    func fromRest() throws {
        let live = try Self.started(Self.workout(rest: 20))
        let after = try Self.logged(live, at: 40)
        #expect(after.beginningCount(at: Self.at(50)) == after.workoutSession)
        // 0:00 at 60, held a moment.
        #expect(after.beginningCount(at: Self.at(60.5)) == after.workoutSession)
        let leave = 60 + LiveWorkout.restHold
        let begun = LiveWorkout(
            workout: after.workout,
            workoutSession: after.beginningCount(at: Self.at(leave + 0.5)),
        )
        #expect(begun.timedSet?.startClock == leave)
        #expect(begun.countStage(at: Self.at(leave + 0.5)) == .counting)
    }

    @Test("A rest that ended long ago opens on Start in from now")
    func afterAway() throws {
        let live = try Self.started(Self.workout(rest: 20))
        let after = try Self.logged(live, at: 40)
        let begun = LiveWorkout(
            workout: after.workout,
            workoutSession: after.beginningCount(at: Self.at(100)),
        )
        #expect(begun.timedSet?.startClock == 100 + Self.sameExerciseLead)
    }

    @Test("Between a set's sides, the right side gets a 5 s Start in as it shows")
    func sides() throws {
        var live = try Self.started(Self.workout())
        for second in [40.0, 80, 120] {
            live = try Self.landed(Self.logged(live, at: second), at: second)
        }
        #expect(live.currentSet?.side == .left)
        let left = try #require(live.timedSet)
        live = try Self.logged(live, at: left.endClock)
        #expect(live.currentSet?.side == .right)
        live = Self.landed(live, at: left.endClock + 0.4)
        #expect(live.timedSet?.startClock == left.endClock + Self.sameExerciseLead)
    }

    @Test("A pause stops the count; resumed, it carries on")
    func pause() throws {
        let live = try Self.started(Self.workout())
        let paused = live.workoutSession.pausing(at: Self.at(20)).resuming(at: Self.at(80))
        let resumed = LiveWorkout(workout: live.workout, workoutSession: paused)
        #expect(resumed.timedSet?.remaining(atClock: paused.clock(at: Self.at(80))) == 20)
    }

    @Test("A count over at launch logs at full time, once; the next set's begins from now")
    func caughtUp() throws {
        let live = try Self.started(Self.workout())
        let caught = try #require(live.handling(.timePassed, at: Self.at(300))?
            .handling(.arrived, at: Self.at(300)))
        #expect(caught.workoutSession.sets.count == 1)
        #expect(caught.workoutSession.sets.first?.clockWhenLogged == 40)
        #expect(caught.timedSet?.startClock == 300 + Self.sameExerciseLead)
    }

    @Test("A count begun for another set is none: the row changed to reps")
    func otherSet() throws {
        var live = try Self.started(Self.workout())
        live.workout.exercises[0].plan.target = .reps(10)
        #expect(live.timedSet == nil)
        #expect(live.countStage(at: Self.at(20)) == nil)
    }

    @Test("A timed set an edit makes current mid-count opens on Start in from the edit")
    func editMakesCurrent() throws {
        var live = try Self.started(Self.workout())
        // The plank counts from 10; at 20 a side plank is moved ahead of it.
        let side = live.workout.exercises.remove(at: 1)
        live.workout.exercises.insert(side, at: 0)
        #expect(live.timedSet == nil, "The plank's count stays with the plank")
        let begun = LiveWorkout(
            workout: live.workout,
            workoutSession: live.beginningCount(at: Self.at(20)),
        )
        #expect(begun.currentSet?.row == side.id)
        #expect(begun.timedSet?.startClock == 20 + Self.lead)
        #expect(begun.countStage(at: Self.at(20)) == .startIn)
    }

    @Test("A time changed mid-count keeps its start; cut below the time done, it logs that time")
    func timeChangedMidCount() throws {
        var live = try Self.started(Self.workout())
        // Counting from 10; at 15, 5 s done, 25 left.
        live.workout.exercises[0].plan.target = .time(seconds: 20)
        let longer = try #require(live.timedSet)
        #expect(longer.startClock == 10)
        #expect(longer.remaining(atClock: 15) == 15)
        #expect(
            live.beginningCount(at: Self.at(15)) == live.workoutSession,
            "No second count begins",
        )
        live.workout.exercises[0].plan.target = .time(seconds: 3)
        let shorter = try #require(live.timedSet)
        #expect(shorter.isOver(atClock: 15))
        let after = try Self.logged(live, at: 15)
        let set = try #require(after.workoutSession.sets.first)
        #expect(set.numbers.target == .time(seconds: 3))
        #expect(set.clockWhenLogged == 13)
    }

    /// The plank started, its count's start at 10 on the clock: in its "Start in" at 4 s, up at
    /// 12 s.
    @Test("An edit settles the phase onto a count begun, off one, never its end, nor mid-sequence")
    func settleEdit() throws {
        let live = try Self.started(Self.workout())
        let count = try #require(live.setCount)
        let set = try #require(live.currentSet)
        var running = LiveWorkoutPhase.running
        let ontoCount = running.settleEdit(on: live, upOn: set, from: nil, at: Self.at(4))
        #expect(ontoCount, "A count begun by the edit enters its Start in")
        #expect(!running.takesLog)
        var dropped = live
        dropped.workoutSession.count = nil
        var countingIn = LiveWorkoutPhase.countingIn
        let offCount = countingIn.settleEdit(on: dropped, upOn: set, from: count, at: Self.at(4))
        #expect(offCount, "The row changed to reps, its count gone")
        #expect(countingIn.takesLog)
        var justRunOut = LiveWorkoutPhase.countingIn
        let runOut = justRunOut.settleEdit(on: live, upOn: set, from: count, at: Self.at(12))
        #expect(!runOut, "A Start in just run out is its watch's to end")
        #expect(!justRunOut.takesLog)
        var same = LiveWorkoutPhase.countingIn
        let unchanged = same.settleEdit(on: live, upOn: set, from: count, at: Self.at(4))
        #expect(!unchanged)
        var held = LiveWorkoutPhase.held(set)
        let midSequence = held.settleEdit(on: live, upOn: set, from: nil, at: Self.at(4))
        #expect(!midSequence)
        #expect(held == .held(set))
    }

    @Test("A count's set changed to reps and back opens on Start in from each change")
    func timedAgain() throws {
        var live = try Self.started(Self.workout())
        let lead = Self.lead
        for (target, at) in [(SetTarget.reps(10), 60.0), (.time(seconds: 30), 62)] {
            var edited = live.workout
            edited.exercises[0].plan.target = target
            live = LiveWorkout(workout: edited, workoutSession: live.droppingCount(for: edited))
            live = LiveWorkout(
                workout: edited,
                workoutSession: live.beginningCount(at: Self.at(at)),
            )
            #expect(live.workoutSession.count?.startClock == at + lead, "as \(target)")
        }
    }
}
