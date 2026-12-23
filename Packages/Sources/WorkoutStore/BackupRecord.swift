import CryptoKit
import Foundation

/// One thing of the person's as a backup holds it: a stored row's document, under the row's own
/// id as text, or, with no payload, its delete. Made from the stored rows, not the domain values,
/// so a row this build can't read, which the values leave out, is in the backup as stored, and is
/// never taken for one gone.
public struct BackupRecord: Equatable, Sendable {
    public enum Kind: String, CaseIterable, Sendable {
        case workout
        case workoutSession
        case exercise
        case customization
        case equipment
        case weekPlan
    }

    public var kind: Kind
    /// The row's own id: a workout's, session's, or week plan's UUID, a created exercise's or
    /// piece's id, a customization's built-in slug.
    public var key: String
    /// The version of the payload's shape, per kind, from 1. A restore skips one it doesn't know.
    public var format: Int
    /// The document, canonical JSON (`BackupDocument.encoded`); nil for a delete.
    public var payload: Data?

    public init(kind: Kind, key: String, format: Int, payload: Data?) {
        self.kind = kind
        self.key = key
        self.format = format
        self.payload = payload
    }

    public var isDelete: Bool {
        payload == nil
    }

    /// The SHA-256 of the payload, hex; empty for a delete. What a receipt keeps.
    var payloadHash: String {
        guard let payload else { return "" }
        return SHA256.hash(data: payload).map { String(format: "%02x", $0) }.joined()
    }
}
