import Foundation
import Testing
@testable import Session
@testable import WorkoutStore

extension AppSessionFinishedTests {
    @Test("A side put right is stored alone, and the workout stays as it was")
    func correctSide() async throws {
        let exercise = try #require(Exercise.builtIn(id: "bulgarian-split-squat"))
        var row = WorkoutExercise(exercise: exercise, weightUnit: .pounds)
        row.plan.sets = 1
        let workout = Workout(name: "Legs", exercises: [row])
        let store = fixture.store()
        try await store.save(workout)
        let session = AppSession(workout: workout, store: store, namer: .muscleGroupsOnly)
        let start = Date.now.addingTimeInterval(-600)
        session.start(on: workout.id, at: start)
        session.landOnFirstSet(at: start)
        let sides = workout.setOrder
        for (index, side) in sides.enumerated() {
            session.log(side, at: start.addingTimeInterval(Double(index + 1) * 60))
        }
        session.finish(at: start.addingTimeInterval(500))

        let planned = row.plannedNumbers(round: 1)
        let fewer = SetNumbers(target: .reps(8), weight: planned.weight)
        let id = try #require(session.finished?.workoutSession.id)
        session.correct([(sides[0], fewer)], in: id)
        #expect(session.current == workout)
        await session.writesLanded()
        func stored() async throws -> [SetNumbers]? {
            try await fixture.store().finishedWorkoutSessions().first { $0.id == id }?
                .sets.map(\.numbers)
        }
        #expect(try await stored() == [fewer, planned])

        // Both kept at once.
        session.correct([(sides[0], planned), (sides[1], fewer)], in: id)
        await session.writesLanded()
        #expect(try await stored() == [planned, fewer])
    }
}
