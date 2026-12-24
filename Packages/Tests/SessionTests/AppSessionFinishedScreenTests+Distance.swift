import Foundation
import Testing
@testable import Session
@testable import WorkoutStore

/// The screen after a workout with a run in it.
extension AppSessionFinishedScreenTests {
    @Test("A run put right and taken as the plan are both stored by their distance")
    func adoptDistance() async throws {
        let running = try #require(Exercise.builtIn(id: "running"))
        let run = Workout(
            name: "Run",
            exercises: [WorkoutExercise(exercise: running, weightUnit: .pounds)],
        )
        let row = run.exercises[0]
        let session = try await finished(run)
        session.showFinished()
        let set = try #require(session.finished?.workoutSession.sets.first?.planned)
        let farther = SetTarget.distance(Distance(1.5, .miles))
        session.correct(set, to: SetNumbers(target: farther, weight: nil))
        session.adopt(row.id, true)
        await session.writesLanded()
        let store = fixture.store()
        let saved = try await store.workout(run.id, weightUnit: .pounds)
        #expect(saved?.exercises[0].plan.target == farther)
        let logged = try await store.finishedWorkoutSessions()
        #expect(logged.first?.sets.first?.numbers.target == farther)

        session.adopt(row.id, false)
        #expect(session.current.exercises.map(\.plan) == run.exercises.map(\.plan))
    }
}
