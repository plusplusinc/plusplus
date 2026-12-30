import Foundation
import SwiftData
import Testing
@testable import WorkoutStore

extension StoreUpgradeTests {
    /// A store in V28's shape: a sandbag with weight, a workout of goblet squats at 45 lb, and
    /// their numbers last set.
    private static func writeV28(at url: URL, sandbag: Equipment, workoutID: UUID) throws {
        let schema = Schema(versionedSchema: StoreSchemaV28.self)
        let old = try ModelContainer(
            for: schema,
            configurations: ModelConfiguration(schema: schema, url: url),
        )
        let context = ModelContext(old)
        let piece = StoreSchemaV25.StoredEquipment(id: sandbag.rawValue)
        piece.name = "Sandbag"
        piece.createdAt = Date(timeIntervalSince1970: 1)
        piece.property = "weight"
        context.insert(piece)
        let workout = StoreSchemaV26.StoredWorkout(id: workoutID)
        workout.name = "Legs"
        workout.editedAt = Date(timeIntervalSinceReferenceDate: 1)
        context.insert(workout)
        let row = StoreSchemaV26.StoredWorkoutExercise(
            id: UUID(),
            exerciseID: "goblet-squat",
            position: 0,
        )
        row.sets = 3
        row.reps = 8
        row.weight = 45
        row.weightUnit = WeightUnit.pounds.rawValue
        context.insert(row)
        row.workout = workout
        let last = StoreSchemaV28.StoredLastNumbers(exerciseID: "goblet-squat")
        last.setAt = Date(timeIntervalSinceReferenceDate: 2)
        last.sets = 3
        last.reps = 8
        last.weight = 45
        last.weightUnit = WeightUnit.pounds.rawValue
        context.insert(last)
        try context.save()
    }

    @Test("A V28 store opens under V29 as it was, every piece following the app, and keeps a unit")
    func upgradeBeforeWeightUnits() async throws {
        let folder = FileManager.default.temporaryDirectory
            .appending(path: "StoreUpgrade-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        let url = folder.appending(path: "PlusPlus.store")
        let (sandbag, workoutID) = (Equipment.newID(), UUID())
        try Self.writeV28(at: url, sandbag: sandbag, workoutID: workoutID)

        let store = try Self.current(at: url)
        let equipment = try await store.exercises(weightUnit: .pounds).equipment
        var piece = try #require(equipment.created(sandbag))
        #expect(piece.name == "Sandbag")
        #expect(piece.property == .weight)
        #expect(equipment.all.allSatisfy { equipment.ownWeightUnit(of: $0) == nil })
        let workout = try #require(try await store.workout(workoutID, weightUnit: .pounds))
        #expect(workout.exercises.map(\.plan)
            == [ExercisePlan(sets: 3, target: .reps(8), weight: Weight(45, .pounds))])
        #expect(try await store.lastNumbers()["goblet-squat"]?.numbers.weight
            == Weight(45, .pounds))

        piece.weightUnit = .kilograms
        try await store.save(piece)
        try await store.save(.kilograms, ofBuiltIn: .kettlebell)
        let reopened = try await Self.current(at: url).exercises(weightUnit: .pounds).equipment
        #expect(reopened.ownWeightUnit(of: sandbag) == .kilograms)
        #expect(reopened.ownWeightUnit(of: .kettlebell) == .kilograms)
        #expect(reopened.ownWeightUnit(of: .barbell) == nil)
    }
}
