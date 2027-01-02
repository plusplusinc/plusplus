import Foundation
import SwiftData

typealias StoredProgression = StoreSchemaV37.StoredProgression

extension Store {
    /// Saves `changes`, all that someone made and changed of the progressions, edited at `now`:
    /// one no longer among them is deleted, and one that didn't change left as it is. A created
    /// exercise that isn't stored is left out, so a save sent before its delete and landing after
    /// it brings nothing back.
    package func save(
        progressions changes: [Progression.ID: ProgressionChange],
        at now: Date = .now,
    ) throws {
        try saveOrRollback { try write(changes, at: now) }
    }

    /// What someone made and changed of the progressions. One this build doesn't have, as a newer
    /// version's, is left unread, and kept by saves.
    func progressionChanges() throws -> [Progression.ID: ProgressionChange] {
        try Dictionary(
            storedProgressions().map { ($0.id, $0.change) },
            uniquingKeysWith: { latest, _ in latest },
        )
    }

    /// Takes the created exercises no longer stored out of every progression, unsaved: a delete's
    /// own save takes them.
    func dropGoneFromProgressions() throws {
        try write(progressionChanges(), at: .now)
    }

    private func write(_ changes: [Progression.ID: ProgressionChange], at now: Date) throws {
        var unwritten = try withoutGone(changes)
        for row in try storedProgressions() {
            // Also any but the latest for one id, as sync could leave.
            guard let change = unwritten.removeValue(forKey: row.id) else {
                modelContext.delete(row)
                continue
            }
            row.write(change, at: now)
        }
        for change in unwritten.values {
            let new = StoredProgression(id: change.id)
            modelContext.insert(new)
            new.write(change, at: now)
        }
    }

    /// `changes` without the created exercises the store doesn't have, and without any that then
    /// comes to nothing.
    private func withoutGone(
        _ changes: [Progression.ID: ProgressionChange],
    ) throws -> [Progression.ID: ProgressionChange] {
        let created = Set(changes.values.flatMap(\.exercises).filter(CreatedExercise.isID))
        guard !created.isEmpty else { return changes }
        let gone = try created
            .subtracting(modelContext.fetch(FetchDescriptor<StoredExercise>()).map(\.id))
        guard !gone.isEmpty else { return changes }
        return try gone.reduce(exercises().with(progressionChanges: changes)) {
            $0.takingOutOfProgressions($1)
        }.progressionChanges
    }

    /// Those this build has, the latest edited first.
    private func storedProgressions() throws -> [StoredProgression] {
        try modelContext.fetch(FetchDescriptor<StoredProgression>(
            sortBy: [SortDescriptor(\.editedAt, order: .reverse)],
        )).filter { Progression.isKnown($0.id) }
    }
}

extension StoredProgression {
    /// As stored, with any exercise this build doesn't have, which the list leaves out.
    fileprivate var change: ProgressionChange {
        ProgressionChange(
            id: id,
            name: name,
            order: Self.ids(exerciseIDs),
            removed: Set(Self.ids(removedIDs)),
            createdAt: createdAt,
        )
    }

    /// Sets only the fields that changed, so an unchanged one stays clean.
    fileprivate func write(_ change: ProgressionChange, at date: Date) {
        let writes = [
            update(\.name, to: change.name),
            update(\.exerciseIDs, to: change.order.joined(separator: ",")),
            update(\.removedIDs, to: change.removed.sorted().joined(separator: ",")),
            update(\.createdAt, to: change.createdAt),
        ]
        if writes.contains(true) {
            editedAt = date
        }
    }

    private static func ids(_ joined: String) -> [Exercise.ID] {
        joined.split(separator: ",").map(String.init)
    }
}
