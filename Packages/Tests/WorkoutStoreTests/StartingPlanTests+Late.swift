import Foundation
import Testing
@testable import WorkoutStore

/// A set logged on the Watch out of reach joins the workout out of order: after the phone's later
/// sets, or, for an exercise removed there, before the phone's last (`LiveWorkout.joining(_:)`).
extension StartingPlanTests {
    @Test(
        "The last set logged is the latest by its time, wherever a late one joined",
        arguments: [false, true],
    )
    func latestByTime(removed: Bool) {
        // Before the phone's last set, yet joined after it; or after it, yet joined before.
        let (wristAt, reps) = removed ? (200.0, 5) : (60, 8)
        let start = Date(timeIntervalSinceReferenceDate: 1000)
        let workout = WatchFixture.benchWorkout
        let row = workout.exercises[0]
        let started = WorkoutSession(workoutID: workout.id, workoutName: "", startedAt: start)
            .logging(PlannedSet(row: row.id, round: 1, side: nil), of: row, at: start + 10)
        // The wrist logs its third set at 5 reps, on its own copy of the workout.
        var linked = LinkedWorkout()
        let state = LinkState(rev: 1, watchSeq: 0, plan: workout, session: started)
        linked.take(state, for: started.id)
        let wrist = PlannedSet(row: row.id, round: 3, side: nil)
        let done = SetNumbers(target: .reps(5), weight: row.plan.weight)
        linked.act(.log(wrist, done: done), at: start + wristAt)

        // The phone, with the exercise taken out and added again where `removed`, logs it at 8.
        var phone = workout
        phone.exercises[0] = removed
            ? WorkoutExercise(exercise: row.exercise, plan: row.plan) : row
        let own = phone.exercises[0]
        let finished = started.logging(
            PlannedSet(row: own.id, round: 2, side: nil),
            of: own,
            done: SetNumbers(target: .reps(8), weight: row.plan.weight),
            at: start + 100,
        ).finishing(at: start + 600)
        let joined = LiveWorkout(workout: phone, workoutSession: finished).joining(linked.pending)
        #expect(joined.sets.count == 3)

        let plan = row.exercise.startingPlan(
            in: .pounds,
            lastSet: nil,
            lastLogged: joined.lastLogged(row.exercise.id),
            on: nil,
        )
        #expect(plan.target == .reps(reps))
    }
}
