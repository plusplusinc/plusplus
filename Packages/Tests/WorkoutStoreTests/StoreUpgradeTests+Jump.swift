import Foundation
import SwiftData
import Testing
@testable import WorkoutStore

extension StoreUpgradeTests {
    @Test("A jump, and a set taken back, last through a relaunch")
    func jumpRelaunches() async throws {
        let folder = FileManager.default.temporaryDirectory
            .appending(path: "StoreUpgrade-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        let url = folder.appending(path: "PlusPlus.store")
        let ids = StoreWholeFixture()
        let sessions = ids.sessions()
        try ids.write(sessions, at: url)
        let store = try Self.current(at: url)
        var running = sessions[2]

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
