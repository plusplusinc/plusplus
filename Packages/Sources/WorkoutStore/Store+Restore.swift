import Foundation
import OSLog
import SwiftData

/// Bringing a backup back onto a phone that has never backed up.
extension Store {
    /// Inserts each record whose key the phone doesn't hold, with a receipt for `owner` marked
    /// restored, all in one save, and changes nothing the phone holds; returns false, changing
    /// nothing, on a phone holding a receipt for any account, as one backed up before. A delete,
    /// a record in a format this build doesn't know, or one that doesn't decode is skipped and
    /// gets no receipt, so nothing ever owes its delete. One week plan comes back, and only onto
    /// a phone with none, since a second would change the one it reads. The receipts an account's
    /// delete leaves under no owner (`forgetBackup(of:)`) don't count as backed up.
    public func restore(_ records: [BackupRecord], for owner: String) throws -> Bool {
        guard try backupOwners().isEmpty else { return false }
        var held = try heldKeys()
        var holdsWeekPlan = try modelContext.fetchCount(FetchDescriptor<StoredWeekPlan>()) > 0
        var skipped = 0
        try saveOrRollback {
            for record in records {
                guard !record.isDelete, !(record.kind == .weekPlan && holdsWeekPlan),
                      !held.contains(RestoreKey(kind: record.kind, key: record.key))
                else { continue }
                guard record.format == BackupDocument.format, let payload = record.payload,
                      (try? insert(record.kind, key: record.key, from: payload)) != nil
                else {
                    skipped += 1
                    continue
                }
                held.insert(RestoreKey(kind: record.kind, key: record.key))
                holdsWeekPlan = holdsWeekPlan || record.kind == .weekPlan
                let receipt = StoredBackupReceipt(
                    owner: owner,
                    kind: record.kind.rawValue,
                    key: record.key,
                )
                receipt.payloadHash = record.payloadHash
                receipt.isRestored = true
                modelContext.insert(receipt)
            }
        }
        if skipped > 0 {
            Logger.storage.notice("A restore skipped \(skipped) records it can't read")
        }
        return true
    }

    private struct RestoreKey: Hashable {
        var kind: BackupRecord.Kind
        var key: String
    }

    /// The key of every row the phone holds, records or not: a session in progress and a
    /// workout kept empty under it count too.
    private func heldKeys() throws -> Set<RestoreKey> {
        var held = Set<RestoreKey>()
        for workout in try modelContext.fetch(FetchDescriptor<StoredWorkout>()) {
            held.insert(RestoreKey(kind: .workout, key: workout.id.uuidString))
        }
        for session in try modelContext.fetch(FetchDescriptor<StoredWorkoutSession>()) {
            held.insert(RestoreKey(kind: .workoutSession, key: session.id.uuidString))
        }
        for exercise in try modelContext.fetch(FetchDescriptor<StoredExercise>()) {
            held.insert(RestoreKey(kind: .exercise, key: exercise.id))
        }
        for customization in try modelContext.fetch(FetchDescriptor<StoredCustomization>()) {
            held.insert(RestoreKey(kind: .customization, key: customization.exerciseID))
        }
        for piece in try modelContext.fetch(FetchDescriptor<StoredEquipment>()) {
            held.insert(RestoreKey(kind: .equipment, key: piece.id))
        }
        return held
    }

    private struct UnreadableKey: Error { }

    /// Inserts the rows of one record's document, unsaved; throws, inserting nothing, when it
    /// doesn't decode or its key isn't a valid id.
    private func insert(_ kind: BackupRecord.Kind, key: String, from payload: Data) throws {
        switch kind {
        case .workout:
            guard let id = UUID(uuidString: key) else { throw UnreadableKey() }
            try insertWorkout(
                id,
                BackupDocument.decoded(BackupDocument.Workout.self, from: payload),
            )
        case .workoutSession:
            guard let id = UUID(uuidString: key) else { throw UnreadableKey() }
            try insertSession(id, BackupDocument.decoded(
                BackupDocument.WorkoutSession.self,
                from: payload,
            ))
        case .exercise:
            try modelContext.insert(BackupDocument.decoded(
                BackupDocument.Exercise.self,
                from: payload,
            ).stored(id: key))
        case .customization:
            try modelContext.insert(BackupDocument.decoded(
                BackupDocument.Customization.self,
                from: payload,
            ).stored(exerciseID: key))
        case .equipment:
            try modelContext.insert(BackupDocument.decoded(
                BackupDocument.Equipment.self,
                from: payload,
            ).stored(id: key))
        case .weekPlan:
            guard let id = UUID(uuidString: key) else { throw UnreadableKey() }
            try modelContext.insert(BackupDocument.decoded(
                BackupDocument.WeekPlan.self,
                from: payload,
            ).stored(id: id))
        }
    }

    private func insertWorkout(_ id: UUID, _ document: BackupDocument.Workout) {
        let workout = StoredWorkout(id: id)
        workout.name = document.name
        workout.editedAt = document.editedAt
        modelContext.insert(workout)
        for (position, item) in document.rows.enumerated() {
            let row = StoredWorkoutExercise(
                id: item.id,
                exerciseID: item.exerciseID,
                position: position,
            )
            row.sets = item.sets
            row.reps = item.reps
            row.seconds = item.seconds
            row.weight = item.weight
            row.weightUnit = item.weightUnit
            row.supersetID = item.supersetID
            row.rest = item.rest
            row.isRestAuto = item.isRestAuto
            row.roundRest = item.roundRest
            row.isRoundRestAuto = item.isRoundRestAuto
            modelContext.insert(row)
            row.workout = workout
        }
    }

    private func insertSession(_ id: UUID, _ document: BackupDocument.WorkoutSession) {
        let session = StoredWorkoutSession(id: id)
        session.workoutID = document.workoutID
        session.workoutName = document.workoutName
        session.startedAt = document.startedAt
        session.endedAt = document.endedAt
        session.pausedSeconds = document.pausedSeconds
        session.pauseTimes = document.pauseTimes
        session.healthActivity = document.activity
        modelContext.insert(session)
        for (position, item) in document.sets.enumerated() {
            let set = StoredLoggedSet(id: item.id)
            set.position = position
            set.rowID = item.rowID
            set.exerciseID = item.exerciseID
            set.exerciseName = item.exerciseName
            set.round = item.round
            set.side = item.side
            set.reps = item.reps
            set.seconds = item.seconds
            set.weight = item.weight
            set.weightUnit = item.weightUnit
            set.plannedReps = item.plannedReps
            set.plannedSeconds = item.plannedSeconds
            set.plannedWeight = item.plannedWeight
            set.plannedWeightUnit = item.plannedWeightUnit
            set.loggedAt = item.loggedAt
            set.clockWhenLogged = item.clockWhenLogged
            set.restAdjustment = item.restAdjustment
            set.timeAdded = item.timeAdded
            set.restSkippedAt = item.restSkippedAt
            modelContext.insert(set)
            set.workoutSession = session
        }
    }

    /// The workout sessions a restore brought back, for any account: Apple Health is not sent
    /// them, as it most often brings its own back.
    func restoredSessions() throws -> Set<UUID> {
        let kind = BackupRecord.Kind.workoutSession.rawValue
        return try Set(modelContext.fetch(FetchDescriptor<StoredBackupReceipt>(
            predicate: #Predicate { $0.kind == kind && $0.isRestored },
        )).compactMap { UUID(uuidString: $0.key) })
    }
}
