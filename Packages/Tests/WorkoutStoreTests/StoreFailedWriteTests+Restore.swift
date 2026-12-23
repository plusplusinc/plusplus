import Foundation
import Testing
@testable import WorkoutStore

/// A backup's restore and receipts, each refused.
extension StoreFailedWriteTests {
    @Test("A restore that fails leaves neither rows nor receipts, and a later save lands neither")
    func restoreAtomic() async throws {
        let source = try BackupFixture()
        try await source.seedEveryKind()
        let records = try await source.store.backupRecords()
        let store = relaunch()
        try refuseSaves()
        await #expect(throws: (any Error).self) {
            try await store.restore(records, for: "account-a")
        }
        #expect(try await store.backupRecords().isEmpty)
        #expect(try await store.backupOwners().isEmpty)
        let relaunched = try await saveSomethingElse(through: store, at: 1)
        #expect(try await relaunched.backupRecords().map(\.kind) == [.workout])
        #expect(try await relaunched.backupOwners().isEmpty)
    }

    @Test("Receipts that fail to save leave everything owed")
    func markAtomic() async throws {
        let store = relaunch()
        try await store.save(Workout(name: "Upper"), at: Self.at(1))
        let owed = try await store.backupOwed(to: "account-a")
        try refuseSaves()
        await #expect(throws: (any Error).self) {
            try await store.markBackedUp(owed, by: "account-a")
        }
        #expect(try await store.backupOwed(to: "account-a") == owed)
    }
}
