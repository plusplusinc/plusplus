import Backup
import Foundation
import Observation
import OSLog
import WorkoutStore

/// Backing workouts up to the account signed in: its state, which Settings will show, and the
/// runs that send what the store owes it (`Store.backupOwed(to:)`). Owned by the app, not by
/// `AppSession`, so a launch with no window can run one with only the store and the client.
///
/// Everything goes on one queue, one job at a time to its end: a run, sign-in, sign-out, the
/// account's delete. Nothing is queued but runs: what is owed is read from the store at each
/// one, so a run that fails, offline or killed, changes nothing, and the next trigger is its
/// retry. Only a refused sign-in is the person's to act on (`signInExpired`); every other
/// failure is logged and shows nothing.
@Observable
public final class WorkoutBackup {
    public enum State: Equatable, Sendable {
        /// The build has no server: nothing about an account shows.
        case unavailable
        case signedOut
        case signedIn
        /// The server refused the session: nothing goes until signing in again.
        case signInExpired
        /// Signed in on a phone backed up to another account and never to this one: nothing
        /// goes until the person says this phone's workouts go to this account too
        /// (`addPhoneWorkouts()`), as someone may sign in on another person's phone.
        case awaitingAnswer
    }

    public private(set) var state: State
    @ObservationIgnored private let client: BackupClient
    @ObservationIgnored private let store: Store?
    @ObservationIgnored private let defaults: UserDefaults
    /// The account signed in, as of the last read or sign-in.
    @ObservationIgnored private var account: BackupAccount?
    /// The accounts the person said may take this phone's workouts, this launch. Once a run
    /// lands, the account's receipts say so for good.
    @ObservationIgnored private var answeredYes: Set<String> = []
    /// What a run waits for before reading the store: the session's writes sent so far, so a
    /// finish or a delete asked for just before is in it. Nil with no session, as at a launch
    /// with no window.
    @ObservationIgnored var beforeRun: (() async -> Void)?
    /// The phone's time zone now; a test sets another.
    @ObservationIgnored var timeZone: () -> String = { TimeZone.current.identifier }
    @ObservationIgnored private lazy var jobs = startJobs()
    /// Whether a run is queued and not yet started, which covers any asked meanwhile.
    @ObservationIgnored private var isRunWaiting = false

    /// The most records one upload carries.
    static let batchSize = 100
    /// The key the time zone last sent to each account is kept under.
    static let timeZonesKey = "backupTimeZonesSent"
    /// Every key this keeps on the device, for a reset.
    public static let keys = [timeZonesKey]

    public init(client: BackupClient, store: Store?, defaults: UserDefaults = .standard) {
        self.client = client
        self.store = store
        self.defaults = defaults
        state = client.isAvailable ? .signedOut : .unavailable
    }

    private enum Job {
        case start
        case run
        case signIn(AppleSignIn, CheckedContinuation<Void, any Error>)
        case signOut(CheckedContinuation<Void, Never>)
        case deleteAccount(String, CheckedContinuation<Void, any Error>)
        /// Every job before it has run.
        case landed(CheckedContinuation<Void, Never>)
    }

    /// Reads who is signed in, then runs: at launch. With no server, nothing is read.
    public func start() {
        guard client.isAvailable else { return }
        jobs.yield(.start)
    }

    /// Sends what the account is owed, once the session's writes so far have landed: at launch,
    /// as the app comes to the front or leaves it, after a finish or a delete from Log. One
    /// already queued and not yet started covers this ask.
    public func backUp() {
        guard state == .signedIn, !isRunWaiting else { return }
        isRunWaiting = true
        jobs.yield(.run)
    }

    /// Signs in with Apple's answer. On a phone never backed up, the account's records come
    /// back first (`Store.restore(_:for:)`); then a run. Throws, still signed out, when the
    /// server refuses or can't be reached.
    public func signIn(_ apple: AppleSignIn) async throws {
        try await withCheckedThrowingContinuation { done in jobs.yield(.signIn(apple, done)) }
    }

    /// One last run, then the session ends. The phone's workouts and receipts stay, so a
    /// delete made while signed out still reaches this account when it signs back in.
    public func signOut() async {
        await withCheckedContinuation { done in jobs.yield(.signOut(done)) }
    }

    /// Deletes the account and its records on the server, with Apple's fresh authorization
    /// code, then forgets the account's receipts. The phone's workouts stay. Throws, changing
    /// nothing, when the server can't be reached: the one failure shown, as it can be tried
    /// again.
    public func deleteAccount(authorizationCode: String) async throws {
        try await withCheckedThrowingContinuation { done in
            jobs.yield(.deleteAccount(authorizationCode, done))
        }
    }

    /// The person's yes to this phone's workouts going to the account signed in, which another
    /// account backed them up to before: a run follows.
    public func addPhoneWorkouts() {
        guard state == .awaitingAnswer, let account else { return }
        answeredYes.insert(account.id)
        state = .signedIn
        backUp()
    }

    /// Returns once every job asked for so far has run. For tests.
    func runsLanded() async {
        await withCheckedContinuation { done in jobs.yield(.landed(done)) }
    }

    private func startJobs() -> AsyncStream<Job>.Continuation {
        let (stream, continuation) = AsyncStream.makeStream(
            of: Job.self,
            bufferingPolicy: .unbounded,
        )
        Task { [weak self] in
            for await job in stream {
                await self?.handle(job)
            }
        }
        return continuation
    }

    private func handle(_ job: Job) async {
        switch job {
        case .start:
            account = await client.account()
            state = account == nil ? .signedOut : .signedIn
            await run()
        case .run:
            await run()
        case let .signIn(apple, done):
            do {
                account = try await client.signIn(apple)
                state = .signedIn
                done.resume()
            } catch {
                Logger.session.error("Signing in to back up didn't work: \(error)")
                done.resume(throwing: error)
                return
            }
            await run()
        case let .signOut(done):
            await run()
            do {
                try await client.signOut()
            } catch {
                Logger.session.error("The server didn't end the session: \(error)")
            }
            account = nil
            state = .signedOut
            done.resume()
        case let .deleteAccount(code, done):
            if let failure = await deleteAccount(code: code) {
                done.resume(throwing: failure)
            } else {
                done.resume()
            }
        case let .landed(done):
            done.resume()
        }
    }

    /// Deletes the account; returns the failure, having changed nothing, if it didn't.
    private func deleteAccount(code: String) async -> (any Error)? {
        guard let account else { return BackupFailure.signInExpired }
        do {
            try await client.deleteAccount(code)
        } catch {
            Logger.session.error("The account didn't delete: \(error)")
            return error
        }
        do {
            try await store?.forgetBackup(of: account.id)
        } catch {
            Logger.session.error("The deleted account's receipts didn't go: \(error)")
        }
        forgetTimeZone(of: account.id)
        self.account = nil
        state = .signedOut
        return nil
    }

    /// One run: on a phone never backed up, the account's records come back first, and nothing
    /// is sent until they have; on one backed up to another account only, nothing goes until
    /// the person answers (`awaitingAnswer`). Then what is owed, in batches, each one's
    /// receipts kept once the server takes it, with the time zone on the first when it changed.
    private func run() async {
        isRunWaiting = false
        await beforeRun?()
        guard state == .signedIn, let account, !account.id.isEmpty, let store else { return }
        do {
            let owners = try await store.backupOwners()
            if owners.isEmpty {
                _ = try await store.restore(client.download(), for: account.id)
            } else if !owners.contains(account.id), !answeredYes.contains(account.id) {
                state = .awaitingAnswer
                return
            }
            let owed = try await store.backupOwed(to: account.id)
            var zone = zoneOwed(to: account.id)
            var batches = stride(from: 0, to: owed.count, by: Self.batchSize).map {
                Array(owed[$0 ..< min($0 + Self.batchSize, owed.count)])
            }
            if batches.isEmpty, zone != nil {
                batches = [[]]
            }
            for batch in batches {
                try await client.upload(BackupUpload(records: batch, timeZone: zone))
                if let sent = zone {
                    keepTimeZone(sent, of: account.id)
                    zone = nil
                }
                try await store.markBackedUp(batch, by: account.id)
            }
        } catch BackupFailure.signInExpired {
            state = .signInExpired
        } catch {
            Logger.session.error("A backup run didn't finish: \(error)")
        }
    }

    /// The phone's time zone, when it isn't the one last sent to `owner`.
    private func zoneOwed(to owner: String) -> String? {
        let zone = timeZone()
        return timeZonesSent[owner] == zone ? nil : zone
    }

    private var timeZonesSent: [String: String] {
        defaults.dictionary(forKey: Self.timeZonesKey) as? [String: String] ?? [:]
    }

    private func keepTimeZone(_ zone: String, of owner: String) {
        var sent = timeZonesSent
        sent[owner] = zone
        defaults.set(sent, forKey: Self.timeZonesKey)
    }

    private func forgetTimeZone(of owner: String) {
        var sent = timeZonesSent
        sent[owner] = nil
        defaults.set(sent, forKey: Self.timeZonesKey)
    }
}
