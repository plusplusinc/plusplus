import Foundation
import SwiftData
import Testing
@testable import WorkoutRules
@testable import WorkoutStore

/// Sections last as long as the store, so each check reads back through the store that saved.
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
        #expect(try await store.workout(workout.id, weightUnit: .pounds) == workout)
        #expect(try await store.workoutsByRecency(weightUnit: .pounds) == [workout])
        #expect(try await store.launch(weightUnit: .pounds).workout == workout)
    }

    @Test("A workout saved without its sections is read without them")
    func forgets() async throws {
        let store = relaunch()
        try await store.save(workout)
        var plain = workout
        for section in workout.sections {
            plain.removeSection(section.id)
        }
        try await store.save(plain)
        #expect(try await store.workout(workout.id, weightUnit: .pounds) == plain)
        #expect(plain.sections.isEmpty)
    }

    @Test("An unnamed workout emptied of exercises is kept for its sections, until they go too")
    func emptied() async throws {
        let store = relaunch()
        var emptied = workout
        emptied.name = ""
        emptied.exercises = []
        try await store.save(emptied)
        #expect(try await store.workoutsByRecency(weightUnit: .pounds) == [emptied])
        #expect(!emptied.holdsNothing)
        emptied.sections = []
        try await store.save(emptied)
        #expect(try await store.workoutsByRecency(weightUnit: .pounds).isEmpty)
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
}
