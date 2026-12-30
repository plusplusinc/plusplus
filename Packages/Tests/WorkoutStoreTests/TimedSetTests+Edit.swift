import Foundation
import Testing
@testable import WorkoutStore

/// An edit while the screen rests, or at rest after the last set: the phase settles where the
/// workout now puts it (`LiveWorkoutPhase.settleEdit(on:from:at:)`), the rule a relaunch opens on.
extension TimedSetTests {
    /// The plank, one set of 30 s resting 60 s after it, then push-ups: its log at 22 on the
    /// clock rests to 82.
    static func plankThenPushUps() throws -> Workout {
        var workout = try workout(rest: 60)
        workout.exercises[0].plan.sets = 1
        workout.exercises.remove(at: 1)
        return workout
    }

    /// `workout`'s first set logged at 22, and the phase a screen settled after it stands in.
    static func resting(_ workout: Workout) throws -> (LiveWorkout, LiveWorkoutPhase) {
        let live = try logged(started(workout), at: 22)
        return (live, LiveWorkoutPhase(resuming: live, at: at(30)))
    }

    /// `live` with `edit` made to its workout at 30 on the clock.
    static func edited(_ live: LiveWorkout, _ edit: (inout Workout) -> Void) throws
        -> LiveWorkout
    {
        var workout = live.workout
        edit(&workout)
        return try #require(live.handling(.edited(workout), at: at(30)))
    }

    /// `phase` settled after an edit that left `live`, the screen up on `set` before it, at 30
    /// on the clock: nil where it stays.
    static func settled(
        _ phase: LiveWorkoutPhase,
        on live: LiveWorkout,
        upOn set: PlannedSet? = nil,
    ) -> LiveWorkoutPhase? {
        var settled = phase
        return settled.settleEdit(on: live, upOn: set, from: nil, at: at(30)) ? settled : nil
    }

    /// Unsettled, the green dot waited at a rest that was gone, the room under the list stayed,
    /// and adding an exercise played the old rest's end, with its heavy tap.
    @Test("An edit mid-rest that leaves nothing to do ends the rest on Finish")
    func editEndsRestOnFinish() throws {
        let (live, resting) = try Self.resting(Self.plankThenPushUps())
        #expect(resting.resting?.isWithinExercise == false)
        let removed = try Self.edited(live) { $0.exercises.removeLast() }
        #expect(removed.situation(at: Self.at(30)) == .allLogged)
        #expect(Self.settled(resting, on: removed) == .running)
    }

    /// Unsettled, the rest's end swapped the figures in place, with no move to the side plank.
    @Test("An edit mid-rest that ends the exercise rests toward the next one")
    func editRestsTowardNextExercise() throws {
        let (live, resting) = try Self.resting(Self.workout(rest: 60))
        #expect(resting.resting?.isWithinExercise == true)
        let lowered = try Self.edited(live) { $0.exercises[0].plan.sets = 1 }
        let rest = try #require(Self.settled(resting, on: lowered)?.resting)
        #expect(!rest.isWithinExercise)
        #expect(!rest.isBack)
        #expect(rest.set == live.workoutSession.sets.last?.planned)
        #expect(rest.beat == .settled, "Drawn and settled, its dot landed")
    }

    @Test("An edit mid-rest that adds a set to the exercise left rests toward that set")
    func editRestsTowardAddedSet() throws {
        let (live, resting) = try Self.resting(Self.plankThenPushUps())
        let raised = try Self.edited(live) { $0.exercises[0].plan.sets = 2 }
        #expect(Self.settled(resting, on: raised)?.resting?.isWithinExercise == true)
    }

    /// Up a row moved above, the rest's end moves the way the rows now lie; a relaunch then
    /// opens on the same rest.
    @Test("An edit mid-rest that moves the next row above rests toward it, back up the rail")
    func editRestsBackUp() throws {
        let (live, resting) = try Self.resting(Self.plankThenPushUps())
        let moved = try Self.edited(live) { $0.exercises.reverse() }
        let settled = try #require(Self.settled(resting, on: moved))
        #expect(settled.resting?.isBack == true)
        #expect(LiveWorkoutPhase(resuming: moved, at: Self.at(30)) == settled)
    }

    /// Unsettled, Log set swapped for Skip rest under a rest already rested, and its end tapped
    /// again.
    @Test("A rest made longer while up on the next set stays over")
    func longerRestStaysOver() throws {
        var push = try WorkoutExercise.builtIn("Push-up") { $0.sets = 2 }
        push.setRest(60)
        let live = try Self.landed(
            Self.logged(Self.started(Workout(exercises: [push])), at: 22),
            at: 84,
        )
        let set = try #require(live.currentSet)
        #expect(live.setCount == nil, "A reps set with no Start in begins no count")
        let longer = try Self.edited(live) { $0.exercises[0].setRest(120) }
        #expect(Self.settled(.running, on: longer, upOn: set) == nil)
    }

    /// The rest's watch ends it, as at its time: a rest set to 0 moves on at once, with its
    /// move, and one made longer runs on.
    @Test("An edit mid-rest toward the same set leaves the rest to its watch")
    func editLeavesRestToItsWatch() throws {
        let (live, resting) = try Self.resting(Self.plankThenPushUps())
        for rest in [0, 90] {
            let changed = try Self.edited(live) { $0.exercises[0].setRest(rest) }
            #expect(Self.settled(resting, on: changed) == nil, "Rest \(rest)")
        }
    }

    /// Unsettled, the screen stayed up on the side plank with Log set, no count begun and none
    /// to come, while the Watch and the Lock Screen said Rest; a log then stored its full time.
    @Test("An exercise added in the rest after the last set shows the rest, its end the count")
    func addAfterLastSetRests() throws {
        var plank = try Self.plankThenPushUps()
        plank.exercises.removeLast()
        let (live, allLogged) = try Self.resting(plank)
        #expect(allLogged == .running, "All logged: Finish")
        let side = try WorkoutExercise.builtIn("Side plank") { $0.sets = 1 }
        let added = try Self.edited(live) { $0.exercises.append(side) }
        guard case .resting = added.situation(at: Self.at(30)) else {
            Issue.record("The rest after the last set did not run toward the exercise added")
            return
        }
        var phase = try #require(Self.settled(allLogged, on: added))
        let rest = try #require(phase.resting)
        #expect(!rest.isWithinExercise)
        #expect(!rest.isBack)
        #expect(!phase.takesLog)
        let ends = phase.endRest()
        #expect(ends, "The rest's watch ends it with the move on")
        let leave = 82 + LiveWorkout.restHold
        let begun = Self.landed(added, at: leave + 0.5)
        #expect(begun.setCount?.startClock == leave + Self.lead, "Its end begins Start in")
    }
}
