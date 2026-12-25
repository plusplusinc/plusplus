import Foundation
import Testing
@testable import Session
@testable import WorkoutStore

extension AppSessionFinishedScreenTests {
    @Test("A side put right is stored alone, and only right after Finish does the plan follow")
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
        session.showFinished()
        session.adopt(row.id, true)

        let planned = row.plannedNumbers(round: 1)
        let fewer = SetNumbers(target: .reps(8), weight: planned.weight)
        session.correct(sides[0], to: fewer)
        #expect(session.current.exercises[0].plannedNumbers(round: 1) == fewer)
        await session.writesLanded()
        let id = try #require(session.finished?.workoutSession.id)
        func stored() async throws -> [SetNumbers]? {
            try await fixture.store().finishedWorkoutSessions().first { $0.id == id }?
                .sets.map(\.numbers)
        }
        #expect(try await stored() == [fewer, planned])

        let least = SetNumbers(target: .reps(6), weight: planned.weight)
        session.correct(sides[1], to: least, inLog: id)
        await session.workoutSessionWritesLanded()
        #expect(try await stored() == [fewer, least])
        #expect(session.current.exercises[0].plannedNumbers(round: 1) == fewer)
    }
}
