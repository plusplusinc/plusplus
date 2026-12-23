import Foundation
import SwiftData
import Testing
@testable import WorkoutStore

/// A restore beside what the phone already holds, and what Apple Health is owed around it.
extension StoreBackupRestoreTests {
    private static let account = "account-a"

    @Test("""
    A backup that isn't a restore, a restore refused, and an account's delete leave Apple \
    Health owed what it was; a restore marks only the sessions it brings
    """)
    func healthOwedOnlyChangesForRestored() async throws {
        let phone = try BackupFixture()
        let seeded = try await phone.seedEveryKind()
        let records = try await phone.store.backupRecords()
        try await phone.store.markBackedUp(records, by: Self.account)
        #expect(try await phone.store.owedToHealth().map(\.id) == [seeded.finished.id])
        #expect(try await !phone.store.restore(records, for: "account-b"))
        #expect(try await phone.store.owedToHealth().map(\.id) == [seeded.finished.id])
        try await phone.store.forgetBackup(of: Self.account)
        #expect(try await phone.store.owedToHealth().map(\.id) == [seeded.finished.id])

        // Restored onto it now, with its own session's key in the backup beside another's.
        let other = try BackupFixture()
        let brought = try await other.seedEveryKind().finished
        let sessions = try await other.store.backupRecords().filter { $0.kind == .workoutSession }
        #expect(try await phone.store.restore(records + sessions, for: Self.account))
        #expect(try await phone.store.finishedWorkoutSessions().map(\.id).sorted()
            == [seeded.finished.id, brought.id].sorted())
        #expect(try await phone.store.owedToHealth().map(\.id) == [seeded.finished.id])
    }

    @Test("""
    A session in progress on the phone stays in progress when the backup holds it finished, \
    a key listed twice comes back once, and its later finish is an upload owed to Health too
    """)
    func heldInProgressStays() async throws {
        let source = try BackupFixture()
        let seeded = try await source.seedEveryKind()
        let records = try await source.store.backupRecords()
        let phone = try BackupFixture()
        var running = seeded.finished
        running.endedAt = nil
        try await phone.store.save(running)

        #expect(try await phone.store.restore(records + records, for: Self.account))
        let store = phone.relaunch()
        #expect(try await store.launch(weightUnit: .pounds).workoutSession?.id == running.id)
        #expect(try await store.finishedWorkoutSessions().isEmpty)
        #expect(try await store.backupRecords()
            == records.filter { $0.kind != .workoutSession })
        #expect(try await store.backupOwed(to: Self.account).isEmpty)

        try await store.save(running.finishing(at: BackupFixture.at(999)))
        let owed = try await store.backupOwed(to: Self.account)
        #expect(owed.map(\.key) == [running.id.uuidString])
        #expect(owed.allSatisfy { !$0.isDelete })
        #expect(try await store.owedToHealth().map(\.id) == [running.id])
    }

    @Test("""
    A backup whose row and set share ids with a row and a set of the phone's own brings its \
    own back and leaves the phone's as they were
    """)
    func sharedRowAndSetIDs() async throws {
        let phone = try BackupFixture()
        let own = try Workout(name: "The phone's own", exercises: [.builtIn("Push-up")])
        try await phone.store.save(own, at: BackupFixture.at(5))
        let row = own.exercises[0]
        let finished = WorkoutSession(
            workoutID: own.id,
            workoutName: own.name,
            startedAt: BackupFixture.at(6),
            sets: [LoggedSet(
                row: row.id,
                exerciseID: row.exercise.id,
                exerciseName: row.exercise.name,
                round: 1,
                side: nil,
                numbers: SetNumbers(target: .reps(3), weight: nil),
                plannedNumbers: SetNumbers(target: .reps(3), weight: nil),
                loggedAt: BackupFixture.at(7),
            )],
        ).finishing(at: BackupFixture.at(8))
        try await phone.store.save(finished)

        // The backup's first row and first set, under the ids of the phone's.
        let source = try BackupFixture()
        let seeded = try await source.seedEveryKind()
        let records = try await source.store.backupRecords().map { record in
            var record = record
            if record.kind == .workout {
                var document = try BackupDocument.decoded(
                    BackupDocument.Workout.self,
                    from: #require(record.payload),
                )
                document.rows[0].id = row.id
                record.payload = try BackupDocument.encoded(document)
            } else if record.kind == .workoutSession {
                var document = try BackupDocument.decoded(
                    BackupDocument.WorkoutSession.self,
                    from: #require(record.payload),
                )
                document.sets[0].id = finished.sets[0].id
                record.payload = try BackupDocument.encoded(document)
            }
            return record
        }

        let before = try await phone.store.backupRecords()
        #expect(try await phone.store.restore(records, for: Self.account))
        let store = phone.relaunch()
        let after = try await store.backupRecords()
        #expect(after.count == before.count + records.count)
        #expect((before + records).allSatisfy { after.contains($0) })
        let sessions = try await store.finishedWorkoutSessions()
        #expect(sessions.first { $0.id == finished.id } == finished)
        #expect(sessions.first { $0.id == seeded.finished.id }?.sets.count == 2)
        #expect(try await store.workout(own.id, weightUnit: .pounds) == own)
        #expect(try await store.workout(seeded.workout.id, weightUnit: .pounds)?
            .exercises.count == 2)
        #expect(try await store.backupOwed(to: Self.account) == before)
    }
}
