import Foundation
import SwiftData
import Testing
@testable import WorkoutStore

/// The app's plan as it was before workout times, ending at V30.
private enum PlanToV30: SchemaMigrationPlan {
    static var schemas: [any VersionedSchema.Type] {
        Array(StoreMigrationPlan.schemas.prefix(30))
    }

    static var stages: [MigrationStage] {
        Array(StoreMigrationPlan.stages.prefix(29))
    }
}

extension StoreUpgradeTests {
    @Test("A V30 store holding one of everything opens as it was, no time set, then keeps times")
    func upgradeBeforeTimes() async throws {
        let folder = FileManager.default.temporaryDirectory
            .appending(path: "StoreUpgrade-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        let url = folder.appending(path: "PlusPlus.store")
        let ids = StoreWholeFixture()
        let sessions = ids.sessions()
        try ids.write(sessions, at: url)
        // Taken to V30, as the build before times left it.
        _ = try WorkoutStoreContainer.make(
            at: url,
            schema: Schema(versionedSchema: StoreSchemaV30.self),
            migrationPlan: PlanToV30.self,
        )

        let store = try Self.current(at: url)
        try await Self.expectGarage(store.workoutsByRecency(weightUnit: .pounds).last, ids)
        #expect(try await store.finishedWorkoutSessions() == [sessions[0], sessions[1]])
        var plan = try await store.weekPlan()
        #expect(plan == WeekPlan(
            trainingDays: [2, 4, 6],
            order: [ids.garageID, ids.shortID],
            ordering: .shuffle,
            seed: 11,
            shuffle: WeekPlan.Shuffle(
                seed: 11,
                round: 2,
                roundStart: StoreWholeFixture.at(41),
                carried: nil,
            ),
            times: WorkoutTimes(),
        ))

        // Every day matching the usual time is still one for each, and Constant and None keep
        // every time set.
        for times in [
            WorkoutTimes(.variable, usual: 1080, byDay: [2: 1080, 4: 1080, 6: 1080]),
            WorkoutTimes(.constant, usual: 0, byDay: [1: 540, 7: 1439]),
            WorkoutTimes(.none, usual: 420, byDay: [1: 540]),
            WorkoutTimes(),
        ] {
            plan.times = times
            try await store.save(plan)
            #expect(try await Self.current(at: url).weekPlan() == plan)
        }
    }
}
