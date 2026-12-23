import Foundation
import WorkoutStore

/// The account a backup is kept under, as the server names it.
public struct BackupAccount: Equatable, Sendable {
    public let id: String

    public init(id: String) {
        self.id = id
    }
}

/// What Apple's sign-in sheet hands back, for the server to check: its identity token, and the
/// nonce whose SHA-256 Apple was given.
public struct AppleSignIn: Equatable, Sendable {
    public let identityToken: String
    public let nonce: String

    public init(identityToken: String, nonce: String) {
        self.identityToken = identityToken
        self.nonce = nonce
    }
}

/// One upload: the records owed, at most a batch, and the phone's time zone when it differs
/// from the one last sent to the account, nil otherwise. The zone is the account's, not any
/// record's, so travel never makes a record owed again.
public struct BackupUpload: Equatable, Sendable {
    public var records: [BackupRecord]
    /// An IANA identifier, such as "America/New_York".
    public var timeZone: String?

    public init(records: [BackupRecord], timeZone: String? = nil) {
        self.records = records
        self.timeZone = timeZone
    }
}

/// A call the client couldn't make.
public enum BackupFailure: Error, Equatable {
    /// There is no server to call: the build has none configured.
    case unavailable
    /// The server refused the session and its refresh: only signing in again goes on.
    case signInExpired
}

/// The app's one way to its backup server: closures, so everything above it is tested with a
/// fake server, and only a live client makes requests. Every call but `account` may throw; a
/// throw other than `BackupFailure.signInExpired` is a failure to try again later (offline, a
/// timeout, the server's own error).
public struct BackupClient: Sendable {
    /// Whether this build has a server to back up to: with none, nothing about an account shows.
    public var isAvailable: Bool
    /// The account signed in on this phone, as the session kept on it says; nil when signed out.
    public var account: @Sendable () async -> BackupAccount?
    /// Signs in with Apple's answer, keeping the session on the phone.
    public var signIn: @Sendable (AppleSignIn) async throws -> BackupAccount
    /// Ends the session on the server and forgets it on the phone, forgetting it even when the
    /// server can't be reached, so `account` reads nil after it, thrown or not.
    public var signOut: @Sendable () async throws -> Void
    /// Stores each record for the account, a delete as one marked deleted.
    public var upload: @Sendable (BackupUpload) async throws -> Void
    /// Every record the account holds, deletes left out.
    public var download: @Sendable () async throws -> [BackupRecord]
    /// Deletes the account and everything it holds, revoking Apple's sign-in with the fresh
    /// authorization code Apple's sheet hands back, then forgets the session.
    public var deleteAccount: @Sendable (_ authorizationCode: String) async throws -> Void

    public init(
        isAvailable: Bool,
        account: @escaping @Sendable () async -> BackupAccount?,
        signIn: @escaping @Sendable (AppleSignIn) async throws -> BackupAccount,
        signOut: @escaping @Sendable () async throws -> Void,
        upload: @escaping @Sendable (BackupUpload) async throws -> Void,
        download: @escaping @Sendable () async throws -> [BackupRecord],
        deleteAccount: @escaping @Sendable (_ authorizationCode: String) async throws -> Void,
    ) {
        self.isAvailable = isAvailable
        self.account = account
        self.signIn = signIn
        self.signOut = signOut
        self.upload = upload
        self.download = download
        self.deleteAccount = deleteAccount
    }

    /// No server: never signed in, and every call refused, so nothing leaves the phone.
    public static let unavailable = Self(
        isAvailable: false,
        account: { nil },
        signIn: { _ in throw BackupFailure.unavailable },
        signOut: { },
        upload: { _ in throw BackupFailure.unavailable },
        download: { throw BackupFailure.unavailable },
        deleteAccount: { _ in throw BackupFailure.unavailable },
    )
}
