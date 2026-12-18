import Foundation
import SwiftData
import Testing
@testable import WorkoutStore

extension StoreUpgradeTests {
    private static let benchID = "barbell-bench-press"

    /// A store in V22's shape: a created "Couch stretch", timed and per side, with a note; bench
    /// press customized in every setting V22 has, with a note; and a workout of a row of each.
    private static func writeV22(at url: URL, createdID: String, workoutID: UUID) throws {
        let schema = Schema(versionedSchema: StoreSchemaV22.self)
        let old = try ModelContainer(
            for: schema,
            configurations: ModelConfiguration(schema: schema, url: url),
        )
        let context = ModelContext(old)
        let created = StoreSchemaV22.StoredExercise(id: createdID)
        created.name = "Couch stretch"
        created.muscleGroups = "legs"
        created.equipment = "bench"
        created.measure = "time"
        created.isPerSide = true
        created.createdAt = Date(timeIntervalSinceReferenceDate: 5)
        created.note = "Squeeze the glute"
        context.insert(created)
        let customized = StoreSchemaV22.StoredCustomization(exerciseID: benchID)
        customized.changed = "name,muscle-groups,equipment,measure,per-side"
        customized.name = "Flat press"
        customized.muscleGroups = "chest,arms"
        customized.equipment = "dumbbells,bench"
        customized.measure = "time"
        customized.isPerSide = true
        customized.editedAt = Date(timeIntervalSinceReferenceDate: 6)
        customized.note = "Elbows tucked"
        context.insert(customized)
        let workout = StoreSchemaV16.StoredWorkout(id: workoutID)
        workout.name = "Hips and a press"
        workout.editedAt = Date(timeIntervalSinceReferenceDate: 1)
        context.insert(workout)
        for (position, exercise) in [createdID, benchID].enumerated() {
            let row = StoreSchemaV16.StoredWorkoutExercise(
                id: UUID(),
                exerciseID: exercise,
                position: position,
            )
            context.insert(row)
            row.workout = workout
        }
        try context.save()
    }

    @Test("A V22 store opens under V23 with every created exercise Strength, all else kept")
    func upgradeBeforeKinds() async throws {
        let folder = FileManager.default.temporaryDirectory
            .appending(path: "StoreUpgrade-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        let url = folder.appending(path: "PlusPlus.store")
        let createdID = CreatedExercise.newID()
        let workoutID = UUID()
        try Self.writeV22(at: url, createdID: createdID, workoutID: workoutID)

        let store = try Self.current(at: url)
        let exercises = try await store.exercises()
        let created = try #require(exercises.created(id: createdID))
        #expect(created.settings == ExerciseSettings(
            name: "Couch stretch",
            muscleGroups: [.legs],
            equipment: [.bench],
            kind: .strength,
            measure: .time,
            isPerSide: true,
        ))
        #expect(created.createdAt == Date(timeIntervalSinceReferenceDate: 5))
        #expect(created.note == "Squeeze the glute")
        let bench = try #require(exercises.exercise(id: Self.benchID))
        #expect(bench.settings == ExerciseSettings(
            name: "Flat press",
            muscleGroups: [.chest, .arms],
            equipment: [.dumbbells, .bench],
            kind: .strength,
            measure: .time,
            isPerSide: true,
        ))
        #expect(bench.note == "Elbows tucked")
        #expect(exercises.customization(id: Self.benchID)?.changed
            == [.name, .muscleGroups, .equipment, .measure, .perSide])
        let workout = try #require(try await store.launch(weightUnit: .pounds).workout)
        #expect(workout.id == workoutID)
        #expect(workout.exercises.map(\.exercise.name) == ["Couch stretch", "Flat press"])

        // A kind set on each survives a relaunch, and changes nothing else.
        var stretch = created
        stretch.kind = .mobility
        try await store.save(stretch)
        var conditioning = bench.settings
        conditioning.kind = .conditioning
        let shipped = try #require(Exercise.builtIn(id: Self.benchID))
        try await store.save(Customization(of: shipped, to: conditioning))
        let reopened = try await Self.current(at: url).exercises()
        #expect(reopened.created(id: createdID) == stretch)
        #expect(reopened.exercise(id: createdID)?.kind == .mobility)
        #expect(reopened.exercise(id: Self.benchID)?.settings == conditioning)
        #expect(reopened.exercise(id: Self.benchID)?.note == "Elbows tucked")
    }
}
