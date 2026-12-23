import Foundation
import SwiftData

/// What a backup holds of the store: a record per stored thing, made from the stored rows alone,
/// so no write path has to know about backup.
extension Store {
    /// Every stored thing as a record, by kind then key. A workout kept empty while in progress,
    /// and a session in progress, are not records. Nothing writes two rows under one key; with
    /// two, one record goes: for a customization the latest edited and a piece the earliest
    /// made, as the store reads them, and otherwise the latest edited or earliest made. Every
    /// fetch is whole or throws: a record missing here would read as a delete.
    public func backupRecords() throws -> [BackupRecord] {
        let exercises = try exercises()
        let names = { (id: String) in exercises.exercise(id: id)?.name }
        var records: [BackupRecord] = []
        func add(_ kind: BackupRecord.Kind, _ key: String, _ document: some Encodable) throws {
            try records.append(BackupRecord(
                kind: kind,
                key: key,
                format: BackupDocument.format,
                payload: BackupDocument.encoded(document),
            ))
        }

        let workouts = try modelContext.fetch(FetchDescriptor<StoredWorkout>(
            sortBy: [SortDescriptor(\.editedAt, order: .reverse)],
        ))
        for workout in Self.firstByKey(workouts, key: \.id.uuidString)
            where !workout.name.isEmpty || !(workout.exercises ?? []).isEmpty
        {
            try add(.workout, workout.id.uuidString, BackupDocument.Workout(workout, names: names))
        }
        var finished = FetchDescriptor<StoredWorkoutSession>(
            predicate: #Predicate { $0.endedAt != nil },
            sortBy: [SortDescriptor(\.endedAt)],
        )
        finished.relationshipKeyPathsForPrefetching = [\.sets]
        for session in try Self.firstByKey(modelContext.fetch(finished), key: \.id.uuidString) {
            guard let document = BackupDocument.WorkoutSession(session) else { continue }
            try add(.workoutSession, session.id.uuidString, document)
        }
        let created = try modelContext.fetch(FetchDescriptor<StoredExercise>(
            sortBy: [SortDescriptor(\.createdAt)],
        ))
        for exercise in Self.firstByKey(created, key: \.id) {
            try add(.exercise, exercise.id, BackupDocument.Exercise(exercise))
        }
        let customizations = try modelContext.fetch(FetchDescriptor<StoredCustomization>(
            sortBy: [SortDescriptor(\.editedAt, order: .reverse)],
        ))
        for customization in Self.firstByKey(customizations, key: \.exerciseID) {
            try add(
                .customization,
                customization.exerciseID,
                BackupDocument.Customization(customization),
            )
        }
        let pieces = try modelContext.fetch(FetchDescriptor<StoredEquipment>(
            sortBy: [SortDescriptor(\.createdAt)],
        ))
        for piece in Self.firstByKey(pieces, key: \.id) {
            try add(.equipment, piece.id, BackupDocument.Equipment(piece))
        }
        let weekPlans = try modelContext.fetch(FetchDescriptor<StoredWeekPlan>(
            sortBy: [SortDescriptor(\.editedAt, order: .reverse)],
        ))
        for weekPlan in Self.firstByKey(weekPlans, key: \.id.uuidString) {
            try add(.weekPlan, weekPlan.id.uuidString, BackupDocument.WeekPlan(weekPlan))
        }
        return records
    }

    /// What the account `owner` is owed: each record whose document hashes otherwise than the
    /// owner's receipt for it, then a delete for each of the owner's receipts whose row is gone.
    /// A receipt of a kind this build doesn't know, from a newer one, is never read as a delete.
    /// Throws, owing nothing, when any read does.
    public func backupOwed(to owner: String) throws -> [BackupRecord] {
        let records = try backupRecords()
        let receipts = try receipts(of: owner)
        var hashes: [ReceiptKey: String] = [:]
        for receipt in receipts {
            hashes[ReceiptKey(receipt)] = receipt.payloadHash
        }
        let uploads = records.filter { hashes[ReceiptKey($0)] != $0.payloadHash }
        let held = Set(records.map(ReceiptKey.init))
        let deletes = Set(hashes.keys).subtracting(held)
            .compactMap { key in
                BackupRecord.Kind(rawValue: key.kind).map {
                    BackupRecord(
                        kind: $0,
                        key: key.key,
                        format: BackupDocument.format,
                        payload: nil,
                    )
                }
            }
            .sorted { ($0.kind.rawValue, $0.key) < ($1.kind.rawValue, $1.key) }
        return uploads + deletes
    }

    /// Keeps what the server acknowledged of `records` for `owner`, in one save: each upload's
    /// receipt takes the hash of the payload sent, so an edit made while it was out stays owed,
    /// and each delete's receipt goes. A receipt made by a restore stays marked so.
    public func markBackedUp(_ records: [BackupRecord], by owner: String) throws {
        let receipts = try receipts(of: owner)
        var byKey: [ReceiptKey: [StoredBackupReceipt]] = [:]
        for receipt in receipts {
            byKey[ReceiptKey(receipt), default: []].append(receipt)
        }
        try saveOrRollback {
            for record in records {
                let held = byKey[ReceiptKey(record)] ?? []
                if record.isDelete {
                    for receipt in held {
                        modelContext.delete(receipt)
                    }
                    continue
                }
                let target = held.first ?? {
                    let new = StoredBackupReceipt(
                        owner: owner,
                        kind: record.kind.rawValue,
                        key: record.key,
                    )
                    modelContext.insert(new)
                    return new
                }()
                target.update(\.payloadHash, to: record.payloadHash)
                for extra in held.dropFirst() {
                    modelContext.delete(extra)
                }
                byKey[ReceiptKey(record)] = [target]
            }
        }
    }

    /// Every account this phone holds a receipt for: none on a phone never backed up.
    public func backupOwners() throws -> Set<String> {
        try Set(modelContext.fetch(FetchDescriptor<StoredBackupReceipt>()).map(\.owner))
            .subtracting([Self.noOwner])
    }

    /// The owner of a restored session's receipt kept after its account is gone: no account.
    static let noOwner = ""

    /// Forgets the backup of `owner`, as once its account is deleted; the rows stay. A restored
    /// session's receipt is kept under no account, so Apple Health still isn't sent it.
    public func forgetBackup(of owner: String) throws {
        let receipts = try receipts(of: owner)
        try saveOrRollback {
            for receipt in receipts {
                if receipt.isRestored, receipt.kind == BackupRecord.Kind.workoutSession.rawValue {
                    receipt.owner = Self.noOwner
                    receipt.payloadHash = ""
                } else {
                    modelContext.delete(receipt)
                }
            }
        }
    }

    private func receipts(of owner: String) throws -> [StoredBackupReceipt] {
        try modelContext.fetch(FetchDescriptor<StoredBackupReceipt>(
            predicate: #Predicate { $0.owner == owner },
        ))
    }

    /// A receipt's or record's kind and key.
    private struct ReceiptKey: Hashable {
        var kind: String
        var key: String

        init(_ receipt: StoredBackupReceipt) {
            kind = receipt.kind
            key = receipt.key
        }

        init(_ record: BackupRecord) {
            kind = record.kind.rawValue
            key = record.key
        }
    }

    /// The first of `rows` under each key, in key order, so the records come out the same way
    /// every time.
    private static func firstByKey<Row>(_ rows: [Row], key: (Row) -> String) -> [Row] {
        var seen: [String: Row] = [:]
        for row in rows where seen[key(row)] == nil {
            seen[key(row)] = row
        }
        return seen.sorted { $0.key < $1.key }.map(\.value)
    }
}
