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
    func outlastsExerciseChange() async throws {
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
        try await expectKept(by: session)
    }

    @Test("Every kind of change is stored as it is made, and a launch after it has them all")
    func keepsEach() async throws {
        let session = session()
        let clap = await session.create(CreatedExercise(name: "Clap push-up", muscleGroups: []))
        session.change(.start("push-up", with: clap.id))
        try await expectKept(by: session)
        session.change(.start("ring-dip", with: "push-up"))
        try await expectKept(by: session)
        let own = session.exercises.progressions.filter { !$0.isBuiltIn }.map(\.id)
        try #require(own.count == 2)
        for edit in [
            // Where its name has it already.
            ProgressionEdit.add(clap.id, to: "push-ups"),
            .rename(own[0], to: "Hotel room, no kit"),
            .reorder(
                own[0],
                to: session.exercises.progression(id: own[0])?.exercises.map(\.id)
                    .reversed() ?? [],
            ),
            .add("push-up", to: "squats"),
            .remove("chin-up", from: "pull-ups"),
            .remove("goblet-squat", from: "squats"),
            .delete(own[1]),
            .clear("pull-ups"),
            .restore("push-up"),
        ] {
            let before = session.exercises
            session.change(edit)
            #expect(session.exercises != before, "\(edit)")
            try await expectKept(by: session)
        }
        #expect(try await relaunch().exercises().progressionChanges.count == 3)
        await session.deleteExercise(clap.id, weightUnit: .pounds)
        try await expectKept(by: session)
    }

    /// Checks that a launch over what has landed has every progression as `session` does.
    private func expectKept(by session: AppSession) async throws {
        await session.writesLanded()
        let launched = try await AppSession(
            opening: relaunch(),
            weightUnit: .pounds,
            namer: .muscleGroupsOnly,
            health: HealthSaving(client: FakeHealth(.off).client, defaults: MemoryDefaults()),
            defaults: MemoryDefaults(),
        )
        #expect(launched.exercises.progressionChanges == session.exercises.progressionChanges)
        #expect(launched.exercises.progressions.map(\.name)
            == session.exercises.progressions.map(\.name))
        #expect(launched.exercises.progressions.map { $0.exercises.map(\.id) }
            == session.exercises.progressions.map { $0.exercises.map(\.id) })
    }
}
