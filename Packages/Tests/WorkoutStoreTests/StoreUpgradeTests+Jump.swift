import Foundation
import SwiftData
import Testing
@testable import WorkoutStore

extension StoreUpgradeTests {
    @Test("A session's jump, whole or on a side, and one set fewer read back as stored")
    func jumpRelaunches() async throws {
        let url = try StoreFile.newURL()
        defer { StoreFile.remove(url) }
        let ids = StoreWholeFixture()
        let sessions = ids.sessions()
        try ids.write(sessions, at: url)
        let store = try Self.current(at: url)
        var running = sessions[2]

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
