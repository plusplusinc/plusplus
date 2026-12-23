import Foundation
import SwiftData
import Testing
@testable import WorkoutStore

/// A backup brought back onto a phone that has never backed up: each record the phone doesn't
/// hold comes back as it was stored, with a receipt, and nothing the phone holds changes.
@Suite("Store backup restore")
struct StoreBackupRestoreTests {
    private let phone: BackupFixture
    private let fresh: BackupFixture
    private static let owner = "account-a"

    init() throws {
        phone = try BackupFixture()
        fresh = try BackupFixture()
    }

    @Test("A store's records restored into an empty store read back as the first store's")
    func roundTrip() async throws {
        let seeded = try await phone.seedEveryKind()
        let records = try await phone.store.backupRecords()
        #expect(try await fresh.store.restore(records, for: Self.owner))

        let store = fresh.relaunch()
        #expect(try await store.backupRecords() == records)
        #expect(try await store.backupOwed(to: Self.owner).isEmpty)
        let restored = try await store.workoutsByRecency(weightUnit: .pounds)
        #expect(try await restored == phone.store.workoutsByRecency(weightUnit: .pounds))
        #expect(restored.map(\.id) == [seeded.workout.id])
        #expect(try await store.finishedWorkoutSessions()
            == phone.store.finishedWorkoutSessions())
        #expect(try await store.exercises() == phone.store.exercises())
        #expect(try await store.weekPlan() == phone.store.weekPlan())
        #expect(try await store.backupOwners() == [Self.owner])
    }

    @Test("""
    Restored onto a phone never signed in, holding a workout of its own, both are kept, and only \
    the phone's own is owed
    """)
    func ontoNeverSignedIn() async throws {
        try await phone.seedEveryKind()
        let records = try await phone.store.backupRecords()
        let own = try Workout(name: "Made before signing in", exercises: [.builtIn("Push-up")])
        try await fresh.store.save(own, at: BackupFixture.at(50))
        #expect(try await fresh.store.restore(records, for: Self.owner))
        let workouts = try await fresh.store.workoutsByRecency(weightUnit: .pounds)
        #expect(workouts.count == 2)
        #expect(workouts.contains(own))
        #expect(try await fresh.store.backupOwed(to: Self.owner).map(\.key)
            == [own.id.uuidString])
    }

    @Test("A record whose key the phone holds is left as the phone holds it, with no receipt")
    func heldKeyUnchanged() async throws {
        let seeded = try await phone.seedEveryKind()
        let records = try await phone.store.backupRecords()
        var mine = seeded.workout
        mine.name = "The phone's own"
        mine.exercises = []
        try await fresh.store.save(Workout(id: mine.id, name: mine.name), at: BackupFixture.at(9))
        #expect(try await fresh.store.restore(records, for: Self.owner))
        #expect(try await fresh.store.workout(mine.id, weightUnit: .pounds)?.name
            == "The phone's own")
        #expect(try await fresh.store.backupOwed(to: Self.owner).map(\.key)
            == [mine.id.uuidString])
    }

    @Test("A phone holding any receipt is restored onto by nothing, so a restore lands once")
    func onlyOnce() async throws {
        try await phone.seedEveryKind()
        let records = try await phone.store.backupRecords()
        #expect(try await fresh.store.restore(records, for: Self.owner))
        let once = try await fresh.store.backupRecords()
        #expect(try await !fresh.store.restore(records, for: Self.owner))
        #expect(try await !fresh.store.restore(records, for: "account-b"))
        #expect(try await fresh.store.backupRecords() == once)
        #expect(try await fresh.store.workoutsByRecency(weightUnit: .pounds).count == 1)
        #expect(try await fresh.store.finishedWorkoutSessions().count == 1)
    }

    @Test("""
    A phone whose restored account was deleted takes the next account's restore, its restored \
    sessions still kept from Health
    """)
    func restoreAfterAccountDeleted() async throws {
        try await phone.seedEveryKind()
        let records = try await phone.store.backupRecords()
        #expect(try await fresh.store.restore(records, for: Self.owner))
        try await fresh.store.forgetBackup(of: Self.owner)
        let bench = try #require(Exercise.builtIn(id: BackupFixture.benchID))
        let later = Workout(
            name: "Later",
            exercises: [WorkoutExercise(exercise: bench, weightUnit: .pounds)],
        )
        try await phone.store.save(later, at: BackupFixture.at(9))
        let next = try await phone.store.backupRecords()
        #expect(try await fresh.store.restore(next, for: "account-b"))
        #expect(try await fresh.store.backupOwners() == ["account-b"])
        #expect(try await !fresh.store.backupOwed(to: "account-b")
            .contains { $0.key == later.id.uuidString })
        #expect(try await fresh.store.owedToHealth().isEmpty)
    }

    @Test("A week plan comes back only onto a phone with none, and only one")
    func weekPlanOnlyOntoNone() async throws {
        try await phone.seedEveryKind()
        let records = try await phone.store.backupRecords()
        let own = WeekPlan(trainingDays: [1], seed: 3)
        try await fresh.store.save(own, at: BackupFixture.at(1))
        #expect(try await fresh.store.restore(records, for: Self.owner))
        #expect(try await fresh.store.weekPlan().trainingDays == [1])
        #expect(try await fresh.store.backupRecords().count { $0.kind == .weekPlan } == 1)
        // Two plans in the backup, onto a phone with none: the first comes back alone.
        let plan = try #require(records.first { $0.kind == .weekPlan })
        let second = BackupRecord(
            kind: .weekPlan,
            key: UUID().uuidString,
            format: plan.format,
            payload: plan.payload,
        )
        let empty = try BackupFixture()
        #expect(try await empty.store.restore([plan, second], for: Self.owner))
        #expect(try await empty.store.backupRecords().map(\.key) == [plan.key])
    }

    @Test("A record in a newer format, or one that doesn't decode, is skipped, never deleted")
    func unknownFormatSkipped() async throws {
        let seeded = try await phone.seedEveryKind()
        var records = try await phone.store.backupRecords()
        let workoutIndex = try #require(records.firstIndex { $0.kind == .workout })
        records[workoutIndex].format = 2
        let exerciseIndex = try #require(records.firstIndex { $0.kind == .exercise })
        records[exerciseIndex].payload = Data("{}".utf8)
        records.append(BackupRecord(kind: .workout, key: "not-a-uuid", format: 1, payload: nil))
        #expect(try await fresh.store.restore(records, for: Self.owner))
        #expect(try await fresh.store.workout(seeded.workout.id, weightUnit: .pounds) == nil)
        #expect(try await fresh.store.exercises().created(id: seeded.created.id) == nil)
        let owed = try await fresh.store.backupOwed(to: Self.owner)
        #expect(owed.allSatisfy { !$0.isDelete })
        #expect(owed.isEmpty)
    }

    @Test("""
    After a restore nothing is owed to Apple Health, even once the account is deleted; a \
    workout finished after it is
    """)
    func healthAfterRestore() async throws {
        let seeded = try await phone.seedEveryKind()
        #expect(try await phone.store.owedToHealth().map(\.id) == [seeded.finished.id])
        #expect(try await fresh.store.restore(phone.store.backupRecords(), for: Self.owner))
        #expect(try await fresh.store.owedToHealth().isEmpty)
        try await fresh.store.forgetBackup(of: Self.owner)
        #expect(try await fresh.store.owedToHealth().isEmpty)
        #expect(try await fresh.store.backupOwners().isEmpty)
        let later = WorkoutSession(
            workoutID: seeded.workout.id,
            workoutName: seeded.workout.name,
            startedAt: BackupFixture.at(300),
        ).finishing(at: BackupFixture.at(400))
        try await fresh.store.save(later)
        #expect(try await fresh.store.owedToHealth().map(\.id) == [later.id])
    }
}
