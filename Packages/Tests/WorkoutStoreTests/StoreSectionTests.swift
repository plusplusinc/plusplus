import Foundation
import SwiftData
import Testing
@testable import WorkoutRules
@testable import WorkoutStore

/// What a workout's sections come back as after a relaunch, which each check reads through.
@Suite("Workout store sections")
struct StoreSectionTests: StoreFixture {
    let container: ModelContainer
    private let workout: Workout

    init() throws {
        container = try .inMemory()
        var workout = try Workout(
            name: "Sections",
            exercises: ["Push-up", "Plank", "Pull-up"].map { try .builtIn($0) },
        )
        workout.startSection(at: workout.exercises[1].id)
        workout.addSection()
        workout.renameSection(workout.sections[0].id, to: "Before anyone else is up")
        self.workout = workout
    }

    @Test("Every read gives a saved workout its sections, named, unnamed, and empty")
    func reads() async throws {
        let store = relaunch()
        try await store.save(workout)
        let relaunched = relaunch()
        #expect(try await relaunched.workout(workout.id, weightUnit: .pounds) == workout)
        #expect(try await relaunched.workoutsByRecency(weightUnit: .pounds) == [workout])
        #expect(try await relaunched.launch(weightUnit: .pounds).workout == workout)
    }

    @Test("A workout whose sections are all removed is stored as one that never had any")
    func forgets() async throws {
        let store = relaunch()
        try await store.save(workout)
        var plain = workout
        for section in workout.sections {
            plain.removeSection(section.id)
        }
        try await store.save(plain)
        #expect(try await relaunch().workout(workout.id, weightUnit: .pounds) == plain)
        #expect(plain.sections.isEmpty)
        let stored = try stored()
        #expect(stored.sectionIDs == nil)
        #expect(stored.sectionNames == nil)
        #expect(stored.exercises?.allSatisfy { $0.sectionID == nil } == true)
    }

    @Test("An unnamed workout emptied of exercises is kept for its sections, until they go too")
    func emptied() async throws {
        let store = relaunch()
        var emptied = workout
        emptied.name = ""
        emptied.exercises = []
        try await store.save(emptied)
        #expect(try await relaunch().workoutsByRecency(weightUnit: .pounds) == [emptied])
        #expect(!emptied.holdsNothing)
        emptied.sections = []
        try await store.save(emptied)
        #expect(try await relaunch().workoutsByRecency(weightUnit: .pounds).isEmpty)
    }

    @Test("A save that fails leaves the sections as last saved")
    func failedSave() async throws {
        let store = relaunch()
        try await store.save(workout)
        var edited = workout
        edited.removeSection(workout.sections[0].id)
        await store.refuseSaves { _ in true }
        await #expect(throws: Store.SaveRefused.self) { try await store.save(edited) }
        #expect(try await store.workout(workout.id, weightUnit: .pounds) == workout)
    }

    @Test("Sections moved into, out of, and renamed come back as last saved")
    func edits() async throws {
        let store = relaunch()
        try await store.save(workout)
        var edited = workout
        edited.removeSection(workout.sections[0].id)
        edited.addSection()
        edited.renameSection(edited.sections[1].id, to: "Later 🧊")
        try edited.add(.builtIn("Push-up"), to: edited.sections[1].id)
        try await store.save(edited)
        #expect(try await relaunch().workout(workout.id, weightUnit: .pounds) == edited)
    }

    @Test("A workout in progress opens in its sections, those emptied during it kept")
    func inProgress() async throws {
        let store = relaunch()
        try await store.save(workout)
        let workoutSession = WorkoutSession(
            workoutID: workout.id,
            workoutName: workout.name,
            startedAt: Self.at(10),
        )
        try await store.save(workoutSession)
        var edited = workout
        edited.exercises.removeFirst()
        try await store.save(edited, keepsEmpty: true)
        #expect(try await relaunch().launch(weightUnit: .pounds)
            == .inProgress(edited, workoutSession))
        // Emptied and unnamed, it is still there for its sections once the session ends.
        edited.name = ""
        edited.exercises = []
        try await store.save(edited, keepsEmpty: true)
        try await store.save(workoutSession.finishing(at: Self.at(20)))
        #expect(try await relaunch().workoutsByRecency(weightUnit: .pounds) == [edited])
    }

    @Test("Deleting the only exercise, one created, of an unnamed workout leaves its sections")
    func deletedExercise() async throws {
        let store = relaunch()
        let created = CreatedExercise(name: "Ring row", muscleGroups: [.back], equipment: [])
        try await store.save(created)
        let exercise = try #require(try await store.exercises().exercise(id: created.id))
        var made = Workout(exercises: [WorkoutExercise(exercise: exercise, weightUnit: .pounds)])
        made.startSection(at: made.exercises[0].id)
        try await store.save(made)
        try await store.deleteExercise(created.id)
        made.exercises = []
        #expect(try await relaunch().workoutsByRecency(weightUnit: .pounds) == [made])
    }

    @Test("""
    Sections stored with too few or too many names, one twice, or a row in none or an unknown \
    one, read with every exercise
    """)
    func lenient() async throws {
        try await relaunch().save(workout)
        let ids = workout.sections.map(\.id)
        let rows = workout.exercises.map(\.id)
        try change { stored in
            stored.sectionIDs = [ids[0], ids[1], ids[0], ids[2]]
            stored.sectionNames = ["Early"]
            for row in stored.exercises ?? [] where row.id != rows[0] {
                row.sectionID = row.id == rows[1] ? UUID() : nil
            }
        }
        let short = try #require(
            try await relaunch().workout(workout.id, weightUnit: .pounds),
        )
        #expect(short.sections.map(\.id) == ids)
        #expect(short.sections.map(\.name) == ["Early", "", ""])
        #expect(short.exercises.map(\.id) == rows)
        #expect(short.exercises.map(\.sectionID) == [ids[0], ids[0], ids[0]])

        try change { stored in
            stored.sectionIDs = ids
            stored.sectionNames = ["a", "b", "c", "d"]
        }
        let long = try await relaunch().workout(workout.id, weightUnit: .pounds)
        #expect(long?.sections.map(\.name) == ["a", "b", "c"])
    }

    private func stored() throws -> StoredWorkout {
        try #require(try ModelContext(container).fetch(FetchDescriptor<StoredWorkout>()).first)
    }

    /// Changes the stored workout as something other than this build's saves could leave it.
    private func change(_ edit: (StoredWorkout) -> Void) throws {
        let context = ModelContext(container)
        try edit(#require(try context.fetch(FetchDescriptor<StoredWorkout>()).first))
        try context.save()
    }
}
