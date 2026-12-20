import Foundation
import SwiftData
import Testing
@testable import WorkoutStore

extension StoreUpgradeTests {
    /// A store in V23's shape: a created exercise with a bench, and bench press customized to
    /// dumbbells and a bench.
    private static func writeV23(at url: URL, createdID: String) throws {
        let schema = Schema(versionedSchema: StoreSchemaV23.self)
        let old = try ModelContainer(
            for: schema,
            configurations: ModelConfiguration(schema: schema, url: url),
        )
        let context = ModelContext(old)
        let created = StoreSchemaV23.StoredExercise(id: createdID)
        created.name = "Hip flexor stretch on blocks"
        created.muscleGroups = "legs"
        created.equipment = "bench"
        created.kind = "stretch"
        context.insert(created)
        let customized = StoreSchemaV23.StoredCustomization(exerciseID: "barbell-bench-press")
        customized.changed = "equipment"
        customized.equipment = "dumbbells,bench"
        customized.editedAt = Date(timeIntervalSinceReferenceDate: 6)
        context.insert(customized)
        try context.save()
    }

    @Test("A V23 store opens under V24 with no pieces of its own, and keeps one saved then")
    func upgradeBeforeEquipment() async throws {
        let folder = FileManager.default.temporaryDirectory
            .appending(path: "StoreUpgrade-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        let url = folder.appending(path: "PlusPlus.store")
        let createdID = CreatedExercise.newID()
        try Self.writeV23(at: url, createdID: createdID)

        let store = try Self.current(at: url)
        let exercises = try await store.exercises()
        #expect(exercises.equipment == .builtIn)
        #expect(exercises.exercise(id: createdID)?.equipment == [.bench])
        #expect(exercises.exercise(id: createdID)?.kind == .mobility)
        #expect(exercises.exercise(id: "barbell-bench-press")?.equipment == [.dumbbells, .bench])

        let blocks = CreatedEquipment(name: "Blocks", createdAt: Date(timeIntervalSince1970: 1))
        try await store.save(blocks)
        var created = try #require(exercises.created(id: createdID))
        created.equipment.insert(blocks.id)
        try await store.save(created)
        let reopened = try await Self.current(at: url).exercises()
        #expect(reopened.equipment.created(blocks.id) == blocks)
        #expect(reopened.exercise(id: createdID)?.equipment == [.bench, blocks.id])
    }

    @Test("A V24 store opens under V25 with its pieces kept, holding nothing, and keeps a weight")
    func upgradeBeforeProperties() async throws {
        let folder = FileManager.default.temporaryDirectory
            .appending(path: "StoreUpgrade-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        let url = folder.appending(path: "PlusPlus.store")
        let sandbag = Equipment.newID()
        let createdID = CreatedExercise.newID()
        do {
            let schema = Schema(versionedSchema: StoreSchemaV24.self)
            let old = try ModelContainer(
                for: schema,
                configurations: ModelConfiguration(schema: schema, url: url),
            )
            let context = ModelContext(old)
            let piece = StoreSchemaV24.StoredEquipment(id: sandbag.rawValue)
            piece.name = "Sandbag"
            piece.createdAt = Date(timeIntervalSince1970: 1)
            context.insert(piece)
            let created = StoreSchemaV23.StoredExercise(id: createdID)
            created.name = "Sandbag carry"
            created.equipment = sandbag.rawValue
            context.insert(created)
            try context.save()
        }

        let store = try Self.current(at: url)
        let exercises = try await store.exercises()
        let piece = try #require(exercises.equipment.created(sandbag))
        #expect(piece.name == "Sandbag")
        #expect(piece.property == nil)
        #expect(exercises.exercise(id: createdID)?.equipment == [sandbag])
        #expect(exercises.exercise(id: createdID)?.load == nil)

        var weighted = piece
        weighted.property = .weight
        try await store.save(weighted)
        let reopened = try await Self.current(at: url).exercises()
        #expect(reopened.equipment.created(sandbag)?.property == .weight)
        #expect(reopened.exercise(id: createdID)?.load == .single)
    }
}
