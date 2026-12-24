import Foundation
import SwiftData
import Testing
@testable import WorkoutStore

/// The unit each piece of equipment weighs in, through the store, and what a change of unit
/// leaves alone. A relaunch is a second store over the same container.
@Suite("Workout store equipment units")
struct StoreEquipmentUnitTests {
    private let container: ModelContainer

    init() throws {
        container = try WorkoutStoreContainer.make(mode: .inMemory, schema: Store.schema)
    }

    private func relaunch() -> Store {
        Store(modelContainer: container)
    }

    private func rows() throws -> [StoredEquipment] {
        try ModelContext(container).fetch(FetchDescriptor<StoredEquipment>())
    }

    @Test("A built-in's unit comes back, names nothing, and leaves no row once cleared")
    func builtIn() async throws {
        try await relaunch().save(.kilograms, ofBuiltIn: .kettlebell)
        let equipment = try await relaunch().exercises(weightUnit: .pounds).equipment
        #expect(equipment.ownWeightUnit(of: .kettlebell) == .kilograms)
        #expect(equipment.ownWeightUnit(of: .barbell) == nil)
        #expect(equipment.all == EquipmentList.builtIn.all)
        #expect(equipment.name(of: .kettlebell) == EquipmentList.builtIn.name(of: .kettlebell))

        try await relaunch().save(.pounds, ofBuiltIn: .kettlebell)
        #expect(try rows().map(\.weightUnit) == ["lb"])
        try await relaunch().save(nil, ofBuiltIn: .kettlebell)
        #expect(try rows().isEmpty)
    }

    @Test("A created piece's unit comes back; one this build doesn't know follows the app's")
    func created() async throws {
        let sandbag = CreatedEquipment(
            name: "Sandbag",
            createdAt: Date(timeIntervalSince1970: 1),
            property: .weight,
            weightUnit: .kilograms,
        )
        try await relaunch().save(sandbag)
        #expect(try await relaunch().exercises().equipment.created(sandbag.id) == sandbag)

        let context = ModelContext(container)
        try #require(try context.fetch(FetchDescriptor<StoredEquipment>()).first)
            .weightUnit = "stone"
        try context.save()
        var read = try #require(try await relaunch().exercises().equipment.created(sandbag.id))
        #expect(read.weightUnit == nil)
        read.name = "Bag"
        try await relaunch().save(read)
        #expect(try rows().map(\.weightUnit) == ["stone"])
    }

    @Test("Opened and saved again under another unit, a workout keeps the weight it stored")
    func neverRewritten() async throws {
        let bench = try WorkoutExercise.builtIn("Barbell bench press") {
            $0.weight = Weight(135, .pounds)
        }
        let workout = Workout(name: "Push", exercises: [bench])
        try await relaunch().save(workout)
        var read = try #require(try await relaunch().workout(workout.id, weightUnit: .kilograms))
        #expect(read.exercises[0].shownWeight?.unit == .kilograms)
        read.exercises[0].step(.target, by: .up)
        try await relaunch().save(read)
        let stored = try #require(try ModelContext(container)
            .fetch(FetchDescriptor<StoredWorkoutExercise>()).first)
        #expect(stored.weight == 135)
        #expect(stored.weightUnit == "lb")
    }
}
