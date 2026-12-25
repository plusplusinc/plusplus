import Foundation
import SwiftData
import Testing
@testable import WorkoutStore

/// The app's plan as it was before heart rate targets, ending at V31.
private enum PlanToV31: SchemaMigrationPlan {
    static var schemas: [any VersionedSchema.Type] {
        Array(StoreMigrationPlan.schemas.prefix(31))
    }

    static var stages: [MigrationStage] {
        Array(StoreMigrationPlan.stages.prefix(30))
    }
}

extension StoreUpgradeTests {
    /// That everything else opens as it was is `upgradeBeforeHeartRateAndJump`'s.
    @Test("A V31 store's ride opens with no target set, then keeps one")
    func upgradeBeforeHeartRateTargets() async throws {
        let folder = FileManager.default.temporaryDirectory
            .appending(path: "StoreUpgrade-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        let url = folder.appending(path: "PlusPlus.store")
        let rideID = UUID()
        try Self.writeV31(ride: rideID, at: url)

        let store = try Self.current(at: url)
        let last = try #require(try await store.lastNumbers()["cycling"]).numbers
        #expect(last.sets == 2)
        #expect(last.heartRateTarget == nil)

        var ride = try #require(try await store.workout(rideID, weightUnit: .pounds))
        #expect(ride.exercises.map(\.plan.sets) == [3])
        #expect(ride.exercises.map(\.plan.heartRateTarget) == [.neverSet])
        ride.exercises[0].plan.heartRateTarget = .range(HeartRateRange(low: 118, high: 136))
        try await store.save(ride)
        let reopened = try await Self.current(at: url).workout(rideID, weightUnit: .pounds)
        #expect(reopened?.exercises.map(\.plan) == ride.exercises.map(\.plan))
    }

    /// Takes the store at `url` to V31, as the build before targets left it, with a ride and its
    /// numbers last set.
    private static func writeV31(ride id: UUID, at url: URL) throws {
        let context = try ModelContext(WorkoutStoreContainer.make(
            at: url,
            schema: Schema(versionedSchema: StoreSchemaV31.self),
            migrationPlan: PlanToV31.self,
        ))
        let workout = StoreSchemaV30.StoredWorkout(id: id)
        let row = StoreSchemaV30.StoredWorkoutExercise(
            id: UUID(),
            exerciseID: "cycling",
            position: 0,
        )
        row.sets = 3
        context.insert(workout)
        workout.exercises = [row]
        let last = StoreSchemaV30.StoredLastNumbers(exerciseID: "cycling")
        (last.setAt, last.sets) = (Date(timeIntervalSinceReferenceDate: 2), 2)
        context.insert(last)
        try context.save()
    }
}
