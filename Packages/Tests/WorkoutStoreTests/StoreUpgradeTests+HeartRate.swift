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
    @Test("A V31 store holding one of everything opens as it was, then keeps a ride's heart rate")
    func upgradeBeforeHeartRateTargets() async throws {
        let folder = FileManager.default.temporaryDirectory
            .appending(path: "StoreUpgrade-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        let url = folder.appending(path: "PlusPlus.store")
        let ids = StoreWholeFixture()
        let sessions = ids.sessions()
        try ids.write(sessions, at: url)
        let rideID = UUID()
        try Self.writeV31(ride: rideID, at: url)

        let store = try Self.current(at: url)
        let garage = try await store.workout(ids.garageID, weightUnit: .pounds)
        Self.expectGarage(garage, ids)
        #expect(try await store.finishedWorkoutSessions() == [sessions[0], sessions[1]])
        #expect(try await store.weekPlan().times == WorkoutTimes(.constant, usual: 420, byDay: [:]))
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

    /// Takes the store at `url` to V31, as the build before targets left it, with a ride, its
    /// numbers last set, and a time to work out.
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
        for plan in try context.fetch(FetchDescriptor<StoreSchemaV31.StoredWeekPlan>()) {
            (plan.usualTime, plan.timeChoice) = (420, WorkoutTimes.Choice.constant.rawValue)
        }
        try context.save()
    }
}
