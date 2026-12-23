import Backup
import Foundation
import Testing
@testable import Session
@testable import WorkoutStore

/// Accounts and devices: another account on a phone backed up to one, a second phone, an edit
/// mid-upload, and the time zone.
extension WorkoutBackupTests {
    @Test("""
    Another account on a phone backed up to one gets nothing until the yes, then everything, \
    and never a delete; the first account, back, gets the delete it is owed
    """)
    func otherAccount() async throws {
        let fixture = try BackupSessionFixture()
        let (_, finished) = try await fixture.seed()
        let fake = FakeBackup(signedIn: "account-a")
        _ = await fixture.launched(fake)
        try await fixture.store().deleteWorkoutSession(finished.id)
        await fake.signOutHere()
        fake.signedIn.withLock { $0 = "account-b" }
        let backup = await fixture.launched(fake)
        #expect(backup.state == .awaitingAnswer)
        #expect(fake.server.withLock { $0["account-b"] } == nil)
        backup.addPhoneWorkouts()
        await backup.runsLanded()
        #expect(try await fake.held(by: "account-b") == fixture.held())
        #expect(fake.deleted(by: "account-b").isEmpty)
        fake.signedIn.withLock { $0 = "account-a" }
        _ = await fixture.launched(fake)
        #expect(fake.deleted(by: "account-a") == ["workoutSession \(finished.id.uuidString)"])
    }

    @Test(
        "A second phone signed in to a backed-up account gets its records, and sends only its own",
    )
    func secondDevice() async throws {
        let first = try BackupSessionFixture()
        try await first.seed(named: "Push")
        let fake = FakeBackup(signedIn: "account-a")
        _ = await first.launched(fake)
        let second = try BackupSessionFixture()
        try await second.seed(named: "Pull")
        let uploadsBefore = fake.uploads.withLock { $0.count }
        _ = await second.launched(fake)
        let sent = fake.uploads.withLock { Array($0.dropFirst(uploadsBefore)) }
        let firstKeys = try await first.held()
        #expect(sent.flatMap(\.records)
            .allSatisfy { !firstKeys.contains("\($0.kind.rawValue) \($0.key)") })
        #expect(try await second.held().isSuperset(of: firstKeys))
        #expect(try await fake.held(by: "account-a") == second.held())
    }

    @Test("A workout edited while its upload is out is owed again, and the next run sends it")
    func editDuringUpload() async throws {
        let fixture = try BackupSessionFixture()
        let (workout, _) = try await fixture.seed()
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
        var edited = workout
        edited.name = "Upper, heavier"
        try await fixture.store().save(edited, at: BackupSessionFixture.at(500))
        fake.release()
        await backup.runsLanded()
        let owed = try await fixture.store().backupOwed(to: "account-a")
        #expect(owed.map(\.key) == [workout.id.uuidString])
        backup.backUp()
        await backup.runsLanded()
        #expect(try await fixture.store().backupOwed(to: "account-a").isEmpty)
    }

    @Test("""
    The time zone goes once with the first upload, again only when it changes, and a change \
    makes no record owed
    """)
    func timeZone() async throws {
        let fixture = try BackupSessionFixture()
        try await fixture.seed()
        let fake = FakeBackup(signedIn: "account-a")
        _ = await fixture.launched(fake, zone: "America/New_York")
        _ = await fixture.launched(fake, zone: "America/New_York")
        _ = await fixture.launched(fake, zone: "Europe/Lisbon")
        let uploads = fake.uploads.withLock { $0 }
        #expect(uploads.map(\.timeZone) == ["America/New_York", "Europe/Lisbon"])
        #expect(uploads.last?.records == [])
        #expect(try await fixture.store().backupOwed(to: "account-a").isEmpty)
    }
}

extension FakeBackup {
    /// Signs the phone out, as Settings will, without a run.
    func signOutHere() async {
        signedIn.withLock { $0 = nil }
    }
}
