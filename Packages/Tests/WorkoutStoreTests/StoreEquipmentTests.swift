import Foundation
import SwiftData
import Testing
@testable import WorkoutStore

/// Pieces of equipment someone created, through the store: saved, renamed, and deleted off
/// every exercise that uses them. A relaunch is a second store over the same container.
@Suite("Workout store equipment")
struct StoreEquipmentTests {
    private let container: ModelContainer

    init() throws {
        container = try WorkoutStoreContainer.make(mode: .inMemory, schema: Store.schema)
    }

    private func relaunch() -> Store {
        Store(modelContainer: container)
    }

    private static let benchID = "barbell-bench-press"

    @Test("A created piece, and an exercise that checks it, come back after a relaunch")
    func roundTrip() async throws {
        let blocks = CreatedEquipment(name: "Blocks", createdAt: Date(timeIntervalSince1970: 1))
        try await relaunch().save(blocks)
        let created = CreatedExercise(
            name: "Hip flexor stretch on blocks",
            muscleGroups: [.legs],
            equipment: [blocks.id, .bench],
        )
        try await relaunch().save(created)
        let shipped = try #require(Exercise.builtIn(id: Self.benchID))
        var settings = shipped.settings
        settings.equipment.insert(blocks.id)
        try await relaunch().save(Customization(of: shipped, to: settings))

        let exercises = try await relaunch().exercises()
        #expect(exercises.equipment.all.contains(blocks.id))
        #expect(exercises.equipment.name(of: blocks.id) == "Blocks")
        #expect(exercises.exercise(id: created.id)?.equipment == [blocks.id, .bench])
        #expect(exercises.exercise(id: Self.benchID)?.equipment.contains(blocks.id) == true)

        var renamed = blocks
        renamed.name = "Yoga blocks"
        try await relaunch().save(renamed)
        let reread = try await relaunch().exercises()
        #expect(reread.equipment.name(of: blocks.id) == "Yoga blocks")
        #expect(reread.equipment.all.count(where: { $0 == blocks.id }) == 1)
    }

    @Test("Delete takes the piece off every exercise, and drops a customization left as shipped")
    func delete() async throws {
        let blocks = CreatedEquipment(name: "Blocks")
        let store = relaunch()
        try await store.save(blocks)
        let created = CreatedExercise(
            name: "Hip flexor stretch on blocks",
            muscleGroups: [.legs],
            equipment: [blocks.id, .bench],
        )
        let untouched = CreatedExercise(
            name: "Dowel pass-through",
            muscleGroups: [.shoulders],
            equipment: [.band],
        )
        try await store.save(created)
        try await store.save(untouched)
        let shipped = try #require(Exercise.builtIn(id: Self.benchID))
        var settings = shipped.settings
        settings.equipment.insert(blocks.id)
        try await store.save(Customization(of: shipped, to: settings))
        // A second built-in whose equipment also changed some other way keeps that change.
        let row = try #require(Exercise.builtIn(id: "dumbbell-row"))
        var rowSettings = row.settings
        rowSettings.equipment = [blocks.id]
        try await store.save(Customization(of: row, to: rowSettings))
        #expect(try await store.exercises().exercises(using: blocks.id).count == 3)

        try await relaunch().deleteEquipment(blocks.id)
        let exercises = try await relaunch().exercises()
        #expect(!exercises.equipment.contains(blocks.id))
        #expect(exercises.created(id: created.id)?.equipment == [.bench])
        #expect(exercises.created(id: untouched.id)?.equipment == [.band])
        #expect(exercises.customization(id: Self.benchID) == nil)
        #expect(exercises.exercise(id: Self.benchID)?.equipment == shipped.equipment)
        #expect(exercises.customization(id: row.id)?.changed == [.equipment])
        #expect(exercises.exercise(id: row.id)?.equipment == [])
        let rows = try ModelContext(container).fetch(FetchDescriptor<StoredCustomization>())
        #expect(rows.map(\.exerciseID) == [row.id])
    }

    @Test(
        "A piece's weight turned off and on again: a row keeps its weight, a new row starts at a step",
    )
    func weightOffAndOn() async throws {
        var sandbag = CreatedEquipment(name: "Sandbag", property: .weight)
        let store = relaunch()
        try await store.save(sandbag)
        let carry = CreatedExercise(
            name: "Sandbag carry",
            muscleGroups: [.legs],
            equipment: [sandbag.id],
        )
        try await store.save(carry)
        let exercise = try #require(try await store.exercises().exercise(id: carry.id))
        var row = WorkoutExercise(exercise: exercise, weightUnit: .pounds)
        #expect(row.plan.weight == Weight(5, .pounds))
        row.plan.weight = Weight(25, .pounds)
        let workout = Workout(name: "Carries", exercises: [row])
        try await store.save(workout, at: .now)

        sandbag.property = nil
        try await relaunch().save(sandbag)
        let off = try await relaunch().workout(workout.id, weightUnit: .pounds)
        #expect(off?.exercises.first?.plan.weight == nil)

        sandbag.property = .weight
        try await relaunch().save(sandbag)
        let on = try await relaunch().workout(workout.id, weightUnit: .pounds)
        #expect(on?.exercises.first?.plan.weight == Weight(25, .pounds))
    }

    @Test("A property a newer build stored reads as none, and stays through a rename")
    func unknownPropertyKept() async throws {
        let store = relaunch()
        var blocks = CreatedEquipment(name: "Blocks")
        try await store.save(blocks)
        let context = ModelContext(container)
        let stored = try #require(try context.fetch(FetchDescriptor<StoredEquipment>()).first)
        stored.property = "level"
        try context.save()

        #expect(try await relaunch().exercises().equipment.created(blocks.id)?.property == nil)
        blocks.name = "Yoga blocks"
        try await relaunch().save(blocks)
        let reread = try ModelContext(container).fetch(FetchDescriptor<StoredEquipment>())
        #expect(reread.map(\.property) == ["level"])
    }
}
