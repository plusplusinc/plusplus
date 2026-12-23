import Foundation
import SwiftData

/// What a backup holds of the store: a record per stored thing, made from the stored rows alone,
/// so no write path has to know about backup.
extension Store {
    /// Every stored thing as a record, by kind then key. A workout kept empty while in progress,
    /// and a session in progress, are not records. With two rows under one key, as sync could
    /// leave, the one the store reads counts: a customization's latest edited, a piece's earliest
    /// made. Every fetch is whole or throws: a record missing here would read as a delete.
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
