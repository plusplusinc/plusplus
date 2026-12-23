import Backup
import Foundation
import SwiftData
import Synchronization
import Testing
@testable import Session
@testable import WorkoutStore

/// A backup server in memory: records under each account by kind and key, a delete kept as a
/// mark, as the server keeps it. It records every call, can be set offline, can refuse the
/// session, and can hold an upload until released.
final class FakeBackup: Sendable {
    nonisolated struct Offline: Error { }

    nonisolated struct Key: Hashable {
        var kind: BackupRecord.Kind
        var key: String
    }

    nonisolated struct Held: Equatable {
        var record: BackupRecord
        var isDeleted: Bool
    }

    let isAvailable: Bool
    /// The account the phone's session is for; nil when signed out.
    let signedIn: Mutex<String?>
    /// The account the next sign-in signs into.
    let signsInAs = Mutex("account-a")
    /// What each account holds.
    let server = Mutex<[String: [Key: Held]]>([:])
    /// Each call, by name.
    let calls = Mutex<[String]>([])
    /// Each upload, as sent.
    let uploads = Mutex<[BackupUpload]>([])
    let isOffline = Mutex(false)
    /// Whether the server refuses the session, as when its refresh is refused.
    let refusesSession = Mutex(false)
    /// Whether the next upload waits for `release()`.
    let holdsNextUpload = Mutex(false)
    private let heldUpload = Mutex<CheckedContinuation<Void, Never>?>(nil)
    private let heldUploads: AsyncStream<Void>
    private let heldUploadArrived: AsyncStream<Void>.Continuation

    init(signedIn: String? = nil, isAvailable: Bool = true) {
        self.isAvailable = isAvailable
        self.signedIn = Mutex(signedIn)
        (heldUploads, heldUploadArrived) = AsyncStream.makeStream()
    }

    /// Returns once an upload is held.
    func uploadHeld() async {
        for await _ in heldUploads {
            return
        }
    }

    func release() {
        heldUpload.withLock { held in
            held?.resume()
            held = nil
        }
    }

    /// What `owner` holds and hasn't deleted, by kind and key.
    func held(by owner: String) -> Set<String> {
        server.withLock { server in
            Set(
                (server[owner] ?? [:]).filter { !$0.value.isDeleted }
                    .map { "\($0.key.kind.rawValue) \($0.key.key)" },
            )
        }
    }

    /// What `owner` holds marked deleted.
    func deleted(by owner: String) -> Set<String> {
        server.withLock { server in
            Set(
                (server[owner] ?? [:]).filter(\.value.isDeleted)
                    .map { "\($0.key.kind.rawValue) \($0.key.key)" },
            )
        }
    }

    /// The calls that send or fetch records: none means nothing left the phone.
    var recordCalls: [String] {
        calls.withLock { $0.filter { ["upload", "download"].contains($0) } }
    }

    private nonisolated func call(_ name: String) throws -> String {
        calls.withLock { $0.append(name) }
        if isOffline.withLock({ $0 }) {
            throw Offline()
        }
        if refusesSession.withLock({ $0 }), name != "signIn" {
            throw BackupFailure.signInExpired
        }
        guard let owner = signedIn.withLock({ $0 }) else { throw BackupFailure.signInExpired }
        return owner
    }

    var client: BackupClient {
        BackupClient(
            isAvailable: isAvailable,
            account: { self.signedIn.withLock { $0 }.map(BackupAccount.init(id:)) },
            signIn: { _ in
                self.calls.withLock { $0.append("signIn") }
                if self.isOffline.withLock({ $0 }) {
                    throw Offline()
                }
                let owner = self.signsInAs.withLock { $0 }
                self.signedIn.withLock { $0 = owner }
                return BackupAccount(id: owner)
            },
            signOut: {
                self.calls.withLock { $0.append("signOut") }
                self.signedIn.withLock { $0 = nil }
            },
            upload: { upload in
                let owner = try self.call("upload")
                if self.holdsNextUpload.withLock({ held in
                    defer { held = false }
                    return held
                }) {
                    await withCheckedContinuation { done in
                        self.heldUpload.withLock { $0 = done }
                        self.heldUploadArrived.yield()
                    }
                }
                self.uploads.withLock { $0.append(upload) }
                self.server.withLock { server in
                    for record in upload.records {
                        let key = Key(kind: record.kind, key: record.key)
                        if record.isDelete {
                            server[owner, default: [:]][key]?.isDeleted = true
                        } else {
                            server[owner, default: [:]][key] = Held(
                                record: record,
                                isDeleted: false,
                            )
                        }
                    }
                }
            },
            download: {
                let owner = try self.call("download")
                return self.server.withLock { server in
                    (server[owner] ?? [:]).values.filter { !$0.isDeleted }.map(\.record)
                }
            },
            deleteAccount: { _ in
                let owner = try self.call("deleteAccount")
                self.server.withLock { $0[owner] = nil }
                self.signedIn.withLock { $0 = nil }
            },
        )
    }
}

/// A store over an in-memory container, a defaults domain of the test's own, and what a backup
/// is made with over them. A second store or backup on the container is a relaunch.
struct BackupSessionFixture {
    let container: ModelContainer
    let defaults: UserDefaults
    private let domain: Domain

    init() throws {
        container = try WorkoutStoreContainer.make(mode: .inMemory, schema: Store.schema)
        domain = Domain()
        defaults = try #require(UserDefaults(suiteName: domain.name))
    }

    static func at(_ seconds: Double) -> Date {
        Date(timeIntervalSinceReferenceDate: seconds)
    }

    func store() -> Store {
        Store(modelContainer: container)
    }

    /// A backup as launched, started, its first run landed, in `zone`.
    func launched(_ fake: FakeBackup, zone: String = "America/New_York") async -> WorkoutBackup {
        let backup = WorkoutBackup(client: fake.client, store: store(), defaults: defaults)
        backup.timeZone = { zone }
        backup.start()
        await backup.runsLanded()
        return backup
    }

    /// A session over the store with the backup, showing `workout`.
    func session(_ backup: WorkoutBackup, workout: Workout = Workout()) -> AppSession {
        AppSession(workout: workout, store: store(), namer: .muscleGroupsOnly, backup: backup)
    }

    /// A saved workout of one built-in exercise, and a finished session of it.
    @discardableResult
    func seed(named name: String = "Upper") async throws -> (Workout, WorkoutSession) {
        let exercise = try #require(Exercise.builtIn(id: "barbell-bench-press"))
        let workout = Workout(
            name: name,
            exercises: [WorkoutExercise(exercise: exercise, weightUnit: .pounds)],
        )
        try await store().save(workout, at: Self.at(1))
        let finished = WorkoutSession(
            workoutID: workout.id,
            workoutName: name,
            startedAt: Self.at(10),
        ).finishing(at: Self.at(70))
        try await store().save(finished)
        return (workout, finished)
    }

    /// The store's records, as kind and key.
    func held() async throws -> Set<String> {
        try await Set(store().backupRecords().map { "\($0.kind.rawValue) \($0.key)" })
    }
}

/// A defaults domain of the test's own, removed once the test is done.
private final class Domain: Sendable {
    let name = "BackupFixture.\(UUID().uuidString)"

    deinit {
        UserDefaults(suiteName: name)?.removePersistentDomain(forName: name)
    }
}
