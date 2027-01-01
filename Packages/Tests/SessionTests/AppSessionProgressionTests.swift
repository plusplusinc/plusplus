import SwiftData
import Testing
@testable import Session
@testable import WorkoutRules
@testable import WorkoutStore

/// The session's changes to the progressions, beside its changes to the exercises in them.
@Suite("Workout session progressions")
struct AppSessionProgressionTests: StoreFixture {
    let container: ModelContainer

    init() throws {
        container = try .inMemory()
    }

    private func session() -> AppSession {
        AppSession(workout: Workout(), store: relaunch(), namer: .muscleGroupsOnly)
    }

    @Test("A created exercise is stored, then in the one it was created for and no other")
    func createsInto() async throws {
        let session = session()
        let exercise = await session.create(CreatedExercise(name: "Step-up", muscleGroups: []))
        #expect(try await relaunch().exercises().exercise(id: exercise.id) == exercise)
        session.change(.add(exercise.id, to: "lunges"))
        #expect(session.exercises.progressions(with: exercise.id).map(\.id) == ["lunges"])
    }

    @Test("One changed while an exercise's own change is being stored keeps both")
    func outlastsExerciseChange() async {
        let session = session()
        let exercise = await session.create(CreatedExercise(name: "Step-up", muscleGroups: []))
        session.change(.add(exercise.id, to: "lunges"))
        var renamed = exercise.settings
        renamed.name = "Box step-up"
        async let customized: Void = session.customize(
            exercise.id,
            to: renamed,
            weightUnit: .pounds,
        )
        session.change(.add("push-up", to: "lunges"))
        await customized
        let names = session.exercises.progression(id: "lunges")?.exercises.map(\.name) ?? []
        #expect(names.contains("Box step-up"))
        #expect(names.contains("Push-up"))

        await session.deleteExercise(exercise.id, weightUnit: .pounds)
        #expect(session.exercises.progression(id: "lunges")?.exercises.map(\.name)
            == names.filter { $0 != "Box step-up" })
    }
}
