import Backup
import Foundation
import Testing
@testable import Session
@testable import WorkoutStore

/// Backing up to the account signed in, over a fake server: what goes, when, and what never
/// does. A second backup on the same container and defaults is a relaunch.
@Suite("Workout backup")
struct WorkoutBackupTests {
    private let fixture: BackupSessionFixture

    init() throws {
        fixture = try BackupSessionFixture()
    }

    @Test("With no server, or signed out, a finish and a delete call nothing that sends or fetches")
    func signedOutSendsNothing() async throws {
        for fake in [FakeBackup(isAvailable: false), FakeBackup()] {
            let backup = await fixture.launched(fake)
            #expect(backup.state == (fake.isAvailable ? .signedOut : .unavailable))
            let (_, finished) = try await fixture.seed()
            let session = fixture.session(backup)
            await session.deleteWorkoutSession(finished.id)
            backup.backUp()
            await session.workoutSessionWritesLanded()
            await backup.runsLanded()
            #expect(fake.recordCalls.isEmpty)
        }
    }

    @Test("Signed in, a finish sends the workout session, and a delete from Log sends its delete")
    func finishThenDelete() async throws {
        let (workout, _) = try await fixture.seed()
        let fake = FakeBackup(signedIn: "account-a")
        let backup = await fixture.launched(fake)
        #expect(try await fake.held(by: "account-a") == fixture.held())
        let session = fixture.session(backup, workout: workout)
        session.start(on: workout.id, at: BackupSessionFixture.at(100))
        let logged = try #require(session.workoutSession)
        session.finish(at: BackupSessionFixture.at(160))
        await backup.runsLanded()
        let key = "workoutSession \(logged.id.uuidString)"
        #expect(fake.held(by: "account-a").contains(key))
        await session.refreshLog()
        await session.deleteWorkoutSession(logged.id)
        await backup.runsLanded()
        #expect(fake.deleted(by: "account-a") == [key])
        #expect(try await fixture.store().backupOwed(to: "account-a").isEmpty)
    }

    @Test("Offline, nothing is lost: a relaunch online sends what was owed, in one run")
    func offlineThenRelaunch() async throws {
        try await fixture.seed()
        let fake = FakeBackup(signedIn: "account-a")
        fake.isOffline.withLock { $0 = true }
        _ = await fixture.launched(fake)
        #expect(fake.held(by: "account-a").isEmpty)
        fake.isOffline.withLock { $0 = false }
        let uploadsBefore = fake.uploads.withLock { $0.count }
        _ = await fixture.launched(fake)
        #expect(try await fake.held(by: "account-a") == fixture.held())
        #expect(fake.uploads.withLock { $0.count } == uploadsBefore + 1)
    }

    @Test("Signing in on a phone never backed up brings the account's records back, then owes none")
    func signInRestores() async throws {
        // The account's records, from a phone backed up before.
        let other = try BackupSessionFixture()
        try await other.seed(named: "Push day, then a long walk home")
        let fake = FakeBackup(signedIn: "account-a")
        _ = await other.launched(fake)
        fake.signedIn.withLock { $0 = nil }
        let backup = await fixture.launched(fake)
        try await fixture.seed(named: "Upper")
        try await backup.signIn(AppleSignIn(identityToken: "token", nonce: "nonce"))
        await backup.runsLanded()
        #expect(backup.state == .signedIn)
        #expect(try await fixture.held().isSuperset(of: other.held()))
        #expect(try await fake.held(by: "account-a") == fixture.held())
        #expect(try await fixture.store().backupOwed(to: "account-a").isEmpty)
        #expect(fake.deleted(by: "account-a").isEmpty)
    }

    @Test("A download that fails sends nothing, and the next run restores before it sends")
    func downloadFails() async throws {
        try await fixture.seed()
        let fake = FakeBackup(signedIn: "account-a")
        fake.server.withLock { $0["account-a"] = [:] }
        fake.isOffline.withLock { $0 = true }
        let backup = await fixture.launched(fake)
        #expect(fake.uploads.withLock { $0.isEmpty })
        fake.isOffline.withLock { $0 = false }
        backup.backUp()
        await backup.runsLanded()
        #expect(fake.calls.withLock { $0.suffix(2) } == ["download", "upload"])
        #expect(try await fake.held(by: "account-a") == fixture.held())
    }

    @Test("Deleting the account deletes it on the server and leaves every workout on the phone")
    func deleteAccount() async throws {
        try await fixture.seed()
        let fake = FakeBackup(signedIn: "account-a")
        let backup = await fixture.launched(fake)
        let held = try await fixture.held()
        try await backup.deleteAccount(authorizationCode: "code")
        #expect(backup.state == .signedOut)
        #expect(fake.server.withLock { $0["account-a"] } == nil)
        #expect(try await fixture.held() == held)
        #expect(try await fixture.store().backupOwners().isEmpty)
    }

    @Test("An account delete that can't reach the server throws and changes nothing")
    func deleteAccountOffline() async throws {
        try await fixture.seed()
        let fake = FakeBackup(signedIn: "account-a")
        let backup = await fixture.launched(fake)
        fake.isOffline.withLock { $0 = true }
        await #expect(throws: FakeBackup.Offline.self) {
            try await backup.deleteAccount(authorizationCode: "code")
        }
        #expect(backup.state == .signedIn)
        #expect(try await fixture.store().backupOwners() == ["account-a"])
    }

    @Test("Signing out sends what is owed first, then ends the session, keeping the receipts")
    func signOut() async throws {
        let fake = FakeBackup(signedIn: "account-a")
        let backup = await fixture.launched(fake)
        try await fixture.seed()
        await backup.signOut()
        #expect(backup.state == .signedOut)
        #expect(fake.calls.withLock { $0.suffix(2) } == ["upload", "signOut"])
        #expect(try await fake.held(by: "account-a") == fixture.held())
        #expect(try await fixture.store().backupOwners() == ["account-a"])
    }

    @Test("A refused session stops the runs and says to sign in again; nothing is forgotten")
    func sessionRefused() async throws {
        try await fixture.seed()
        let fake = FakeBackup(signedIn: "account-a")
        fake.server.withLock { $0["account-a"] = [:] }
        fake.refusesSession.withLock { $0 = true }
        let backup = await fixture.launched(fake)
        #expect(backup.state == .signInExpired)
        let calls = fake.calls.withLock { $0.count }
        backup.backUp()
        await backup.runsLanded()
        #expect(fake.calls.withLock { $0.count } == calls)
    }
}
