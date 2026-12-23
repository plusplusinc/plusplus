import Foundation
import SwiftData

/// V25's shape with what a backup's server last acknowledged (`StoredBackupReceipt`): one model
/// added, every field defaulted, no relationship, so a lightweight stage opens a V25 store with
/// none. V25's models are unchanged, and none is declared again.
enum StoreSchemaV26: VersionedSchema {
    static let versionIdentifier = Schema.Version(26, 0, 0)
    static var models: [any PersistentModel.Type] {
        StoreSchemaV25.models + [StoredBackupReceipt.self]
    }

    /// The server's acknowledgment of one record for one account: the hash of the payload it
    /// took. A record whose document hashes otherwise is owed an upload; a receipt whose row is
    /// gone is owed a delete. In the store, beside the rows, so a restore saves rows and receipts
    /// together, and the two never part. Kept per account and never cleared at sign-out, so a
    /// delete made while signed out still reaches that account, and never another.
    @Model
    final class StoredBackupReceipt {
        /// The account's id.
        var owner = ""
        /// `BackupRecord.Kind`'s raw value; one this build doesn't know is left alone.
        var kind = ""
        var key = ""
        /// The SHA-256 of the payload the server acknowledged, hex. Not `hash`, which the
        /// backing object's own `hash`, a number, answers for.
        var payloadHash = ""
        /// Made by a restore, not on this phone: a restored session is not sent to Apple Health.
        var isRestored = false

        init(owner: String, kind: String, key: String) {
            self.owner = owner
            self.kind = kind
            self.key = key
        }
    }
}

typealias StoredBackupReceipt = StoreSchemaV26.StoredBackupReceipt
