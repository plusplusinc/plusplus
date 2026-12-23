import Foundation
import SwiftData
import Testing
@testable import WorkoutStore

/// What an account is owed, read from the stored rows and its receipts: an upload for each
/// record that changed since the server acknowledged it, a delete for each receipt whose row is
/// gone, and nothing else.
@Suite("Store backup owed")
struct StoreBackupOwedTests {
    private let fixture: BackupFixture
    private static let owner = "account-a"

    init() throws {
        fixture = try BackupFixture()
    }

    /// Seeds every kind and marks all of it backed up for `owner`.
    @discardableResult
    private func backedUp() async throws -> BackupFixture.Seeded {
        let seeded = try await fixture.seedEveryKind()
        let owed = try await fixture.store.backupOwed(to: Self.owner)
        try await fixture.store.markBackedUp(owed, by: Self.owner)
        #expect(try await fixture.store.backupOwed(to: Self.owner).isEmpty)
        return seeded
    }

    /// What is owed, as kind and key, with a delete marked.
    private func owed() async throws -> Set<String> {
        try await Set(fixture.store.backupOwed(to: Self.owner).map {
            "\($0.isDelete ? "delete " : "")\($0.kind.rawValue) \($0.key)"
        })
    }

    @Test("Backed up, nothing is owed, even after a relaunch; another account is owed it all")
    func nothingOwedOnceMarked() async throws {
        try await backedUp()
        #expect(try await fixture.relaunch().backupOwed(to: Self.owner).isEmpty)
        let other = try await fixture.store.backupOwed(to: "account-b")
        #expect(other.count == 6)
        #expect(other.allSatisfy { !$0.isDelete })
        #expect(try await fixture.store.backupOwners() == [Self.owner])
    }

    @Test("An edit owes that record alone")
    func editOwesOne() async throws {
        let seeded = try await backedUp()
        var renamed = seeded.workout
        renamed.name = "Push day"
        try await fixture.store.save(renamed, at: BackupFixture.at(10))
        #expect(try await owed() == ["workout \(seeded.workout.id.uuidString)"])
    }

    @Test("Deleting a workout owes its delete and the week plan it left")
    func deleteWorkoutOwes() async throws {
        let seeded = try await backedUp()
        try await fixture.store.deleteWorkout(seeded.workout.id)
        let weekPlan = try #require(try await fixture.store.backupRecords()
            .first { $0.kind == .weekPlan })
        #expect(try await owed() == [
            "delete workout \(seeded.workout.id.uuidString)",
            "weekPlan \(weekPlan.key)",
        ])
    }

    @Test("Deleting a finished session from Log owes its delete alone")
    func deleteSessionOwes() async throws {
        let seeded = try await backedUp()
        try await fixture.store.deleteWorkoutSession(seeded.finished.id)
        #expect(try await owed() == ["delete workoutSession \(seeded.finished.id.uuidString)"])
    }

    @Test("Deleting a created exercise owes its delete and the workout that lost its row")
    func deleteExerciseOwes() async throws {
        let seeded = try await backedUp()
        try await fixture.store.deleteExercise(seeded.created.id)
        #expect(try await owed() == [
            "delete exercise \(seeded.created.id)",
            "workout \(seeded.workout.id.uuidString)",
        ])
    }

    @Test("Deleting a piece owes its delete and the exercise that used it")
    func deleteEquipmentOwes() async throws {
        let seeded = try await backedUp()
        try await fixture.store.deleteEquipment(seeded.piece.id)
        #expect(try await owed() == [
            "delete equipment \(seeded.piece.id.rawValue)",
            "exercise \(seeded.created.id)",
        ])
    }

    @Test("""
    A customization cleared keeps its note, an upload, with the workout whose row it renamed; \
    its note cleared too, a delete
    """)
    func clearedCustomizationOwes() async throws {
        let seeded = try await backedUp()
        try await fixture.store.clearCustomizations(BackupFixture.benchID)
        #expect(try await owed() == [
            "customization \(BackupFixture.benchID)",
            "workout \(seeded.workout.id.uuidString)",
        ])
        try await fixture.store.markBackedUp(
            fixture.store.backupOwed(to: Self.owner),
            by: Self.owner,
        )
        try await fixture.store.saveNote("", ofBuiltIn: BackupFixture.benchID)
        #expect(try await owed() == ["delete customization \(BackupFixture.benchID)"])
    }

    @Test("An upload marked with what was sent leaves an edit made meanwhile owed")
    func editDuringUploadStaysOwed() async throws {
        let seeded = try await fixture.seedEveryKind()
        let sent = try await fixture.store.backupOwed(to: Self.owner)
        var renamed = seeded.workout
        renamed.name = "Push day"
        try await fixture.store.save(renamed, at: BackupFixture.at(10))
        try await fixture.store.markBackedUp(sent, by: Self.owner)
        #expect(try await owed() == ["workout \(seeded.workout.id.uuidString)"])
    }

    @Test("A row deleted while its upload was out is owed as a delete")
    func deleteDuringUploadOwesDelete() async throws {
        let seeded = try await fixture.seedEveryKind()
        let sent = try await fixture.store.backupOwed(to: Self.owner)
        try await fixture.store.deleteWorkoutSession(seeded.finished.id)
        try await fixture.store.markBackedUp(sent, by: Self.owner)
        #expect(try await owed() == ["delete workoutSession \(seeded.finished.id.uuidString)"])
        try await fixture.store.markBackedUp(
            fixture.store.backupOwed(to: Self.owner),
            by: Self.owner,
        )
        #expect(try await owed().isEmpty)
    }

    @Test("A receipt of a kind this build doesn't know is never owed as a delete")
    func unknownKindNoDelete() async throws {
        try await backedUp()
        let receipt = StoredBackupReceipt(owner: Self.owner, kind: "playlist", key: "p1")
        receipt.payloadHash = "abc"
        fixture.context.insert(receipt)
        try fixture.context.save()
        #expect(try await owed().isEmpty)
    }

    @Test("Forgetting an account's backup removes its receipts alone, and no row")
    func forgetOwnerOnly() async throws {
        try await backedUp()
        let records = try await fixture.store.backupRecords()
        try await fixture.store.markBackedUp(records, by: "account-b")
        try await fixture.store.forgetBackup(of: Self.owner)
        #expect(try await fixture.store.backupOwners() == ["account-b"])
        #expect(try await fixture.store.backupRecords() == records)
        #expect(try await fixture.store.backupOwed(to: Self.owner).count == 6)
    }
}
