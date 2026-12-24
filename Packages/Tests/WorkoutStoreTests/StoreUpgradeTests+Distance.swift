import Foundation
import SwiftData
import Testing
@testable import WorkoutStore

/// The app's plan as it was before distances, ending at V29.
private enum PlanToV29: SchemaMigrationPlan {
    static var schemas: [any VersionedSchema.Type] {
        Array(StoreMigrationPlan.schemas.prefix(29))
    }

    static var stages: [MigrationStage] {
        Array(StoreMigrationPlan.stages.prefix(28))
    }
}

extension StoreUpgradeTests {
    @Test("A V29 store holding one of everything opens as it was, then keeps a distance")
    func upgradeBeforeDistances() async throws {
        let folder = FileManager.default.temporaryDirectory
            .appending(path: "StoreUpgrade-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        let url = folder.appending(path: "PlusPlus.store")
        let ids = StoreWholeFixture()
        let sessions = ids.sessions()
        try ids.write(sessions, at: url)
        try Self.writeV29(at: url)

        let store = try Self.current(at: url)
        let workouts = try await store.workoutsByRecency(weightUnit: .pounds)
        #expect(workouts.map(\.name)
            == [StoreWholeFixture.shortName, StoreWholeFixture.garageName])
        let garage = try #require(workouts.last)
        #expect(garage.exercises.map(\.plan.target)
            == [.reps(10), .reps(12), .time(seconds: 40), .reps(8)])
        #expect(garage.exercises[0].plan.repsBySet.values == [10, 8, 6, 6])
        #expect(garage.exercises.allSatisfy { !$0.plan.distanceBySet.isVariable })
        #expect(try await store.finishedWorkoutSessions() == [sessions[0], sessions[1]])
        #expect(try await store.launch(weightUnit: .pounds).workoutSession == sessions[2])
        let last = try #require(try await store.lastNumbers()["goblet-squat"]).numbers
        #expect(last.reps == 8)
        #expect(last.weight == Weight(45, .pounds))
        #expect(last.distance == nil)

        var run = try DistanceTests.row("running", in: .pounds)
        run.plan.target = .distance(Distance(3.1, .miles))
        var added = garage
        added.exercises.append(run)
        try await store.save(added)
        let reopened = try await Self.current(at: url).workout(garage.id, weightUnit: .pounds)
        #expect(reopened?.exercises.last?.plan.target == .distance(Distance(3.1, .miles)))
        #expect(reopened?.exercises.dropLast().map(\.plan) == garage.exercises.map(\.plan))
    }

    /// Takes the store at `url` to V29, as the build before distances left it, and writes an
    /// exercise's numbers last set, which V26 had none of.
    private static func writeV29(at url: URL) throws {
        let context = try ModelContext(WorkoutStoreContainer.make(
            at: url,
            schema: Schema(versionedSchema: StoreSchemaV29.self),
            migrationPlan: PlanToV29.self,
        ))
        let last = StoreSchemaV28.StoredLastNumbers(exerciseID: "goblet-squat")
        last.setAt = Date(timeIntervalSinceReferenceDate: 2)
        (last.sets, last.reps) = (3, 8)
        (last.weight, last.weightUnit) = (45, WeightUnit.pounds.rawValue)
        context.insert(last)
        try context.save()
    }
}
