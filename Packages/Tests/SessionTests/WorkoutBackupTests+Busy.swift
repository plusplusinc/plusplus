import Backup
import Foundation
import Testing
@testable import Session
@testable import WorkoutStore

/// What changes on the phone while a run's upload is out.
extension WorkoutBackupTests {
    @Test("""
    While an upload is out, the session it carries is deleted, another finishes, the workout \
    is deleted, and a run is asked for five times: one more run follows, and the server holds \
    what the phone does
    """)
    func busyDuringUpload() async throws {
        let fixture = try BackupSessionFixture()
        let (workout, finished) = try await fixture.seed()
        let fake = FakeBackup(signedIn: "account-a")
        fake.server.withLock { $0["account-a"] = [:] }
        fake.holdsNextUpload.withLock { $0 = true }
        let backup = WorkoutBackup(
            client: fake.client,
            store: fixture.store(),
            defaults: fixture.defaults,
        )
        backup.start()
        await fake.uploadHeld()
        try await fixture.store().deleteWorkoutSession(finished.id)
        let second = WorkoutSession(
            workoutID: workout.id,
            workoutName: workout.name,
            startedAt: BackupSessionFixture.at(100),
        ).finishing(at: BackupSessionFixture.at(160))
        try await fixture.store().save(second)
        try await fixture.store().deleteWorkout(workout.id)
        for _ in 0 ..< 5 {
            backup.backUp()
        }
        fake.release()
        await backup.runsLanded()

        #expect(fake.uploads.withLock { $0.count } == 2)
        #expect(try await fake.held(by: "account-a") == fixture.held())
        #expect(fake.deleted(by: "account-a") == [
            "workout \(workout.id.uuidString)",
            "workoutSession \(finished.id.uuidString)",
        ])
        #expect(try await fixture.store().backupOwed(to: "account-a").isEmpty)
        #expect(try await fixture.store().finishedWorkoutSessions().map(\.id) == [second.id])
    }
}
