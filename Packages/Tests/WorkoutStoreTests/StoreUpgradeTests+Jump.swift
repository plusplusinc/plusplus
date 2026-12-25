import Foundation
import SwiftData
import Testing
@testable import WorkoutStore

/// The app's plan as it was before a jump, ending at V31.
private enum PlanToV31: SchemaMigrationPlan {
    static var schemas: [any VersionedSchema.Type] {
        Array(StoreMigrationPlan.schemas.prefix(31))
    }

    static var stages: [MigrationStage] {
        Array(StoreMigrationPlan.stages.prefix(30))
    }
}

extension StoreUpgradeTests {
    @Test("A V31 store holding one of everything opens as it was, no jump, then keeps one")
    func upgradeBeforeJump() async throws {
        let folder = FileManager.default.temporaryDirectory
            .appending(path: "StoreUpgrade-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        let url = folder.appending(path: "PlusPlus.store")
        let ids = StoreWholeFixture()
        let sessions = ids.sessions()
        try ids.write(sessions, at: url)
        // Taken to V31, as the build before a jump left it.
        _ = try WorkoutStoreContainer.make(
            at: url,
            schema: Schema(versionedSchema: StoreSchemaV31.self),
            migrationPlan: PlanToV31.self,
        )

        let store = try Self.current(at: url)
        try await Self.expectGarage(store.workoutsByRecency(weightUnit: .pounds).last, ids)
        #expect(try await store.finishedWorkoutSessions() == [sessions[0], sessions[1]])
        var running = try #require(await store.launch(weightUnit: .pounds).workoutSession)
        #expect(running == sessions[2])
        #expect(running.jump == nil)

        // A relaunch opens where the person jumped, and a set taken back is gone from the store.
        for side in [Side.right, nil] {
            running.jump = PlannedSet(row: UUID(), round: 2, side: side)
            try await store.save(running)
            let relaunched = try await Self.current(at: url).launch(weightUnit: .pounds)
            #expect(relaunched.workoutSession == running)
        }
        running.jump = nil
        running.sets.removeLast()
        try await store.save(running)
        let relaunched = try await Self.current(at: url).launch(weightUnit: .pounds)
        #expect(relaunched.workoutSession == running)
    }
}
