import Foundation
import Testing
@testable import WorkoutStore

/// A timed set still counting when the workout is finished is logged at the time done, but says
/// nothing of what the exercise is next started at.
extension StartingPlanTests {
    @Test("A set the finish cut short doesn't set the next start; one logged early does")
    func cutShortByFinish() throws {
        let live = try TimedSetTests.started(TimedSetTests.workout(rest: 60))
        let set = try #require(live.currentSet)
        let exercise = try #require(live.currentExercise).exercise
        // Counting from 10, of 30 s: finished at 12.
        let cut = live.finishing(at: TimedSetTests.at(12))
        #expect(cut.sets.map(\.numbers.target) == [.time(seconds: 2)])
        #expect(cut.lastLogged(exercise.id) == nil)

        // Between two whole seconds, as a tap nearly always is.
        #expect(live.finishing(at: TimedSetTests.at(22.4)).lastLogged(exercise.id) == nil)

        // Paused by hand at 12, as its count stops there, and finished later.
        var paused = live
        paused.workoutSession = live.workoutSession.pausing(at: TimedSetTests.at(12))
        #expect(paused.finishing(at: TimedSetTests.at(90)).lastLogged(exercise.id) == nil)

        // Logged early at 28, then finished a moment after.
        let early = try #require(live.handling(.did(.log(set)), at: TimedSetTests.at(28)))
        let kept = early.finishing(at: TimedSetTests.at(29)).lastLogged(exercise.id)
        #expect(kept?.last.counted.numbers.target == .time(seconds: 18))
    }

    @Test("A new row's rest is the one its exercise comes with")
    func ownRest() throws {
        let ride = try #require(Exercise.builtIn.first { $0.name == "Stationary bike ride" })
        let plan = ride.startingPlan(in: .pounds, lastSet: nil, lastLogged: nil, on: nil)
        #expect(WorkoutExercise(exercise: ride, plan: plan).rest == 60)
    }

    @Test("A set whose time ran out as the workout finished counts")
    func ranOutAtFinish() throws {
        let live = try TimedSetTests.started(TimedSetTests.workout(rest: 60))
        let exercise = try #require(live.currentExercise).exercise
        let finished = live.finishing(at: TimedSetTests.at(40))
        #expect(finished.lastLogged(exercise.id) != nil)
    }
}
