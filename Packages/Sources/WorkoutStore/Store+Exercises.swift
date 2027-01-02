import Foundation
import SwiftData

extension Store {
    /// The workout `id` as stored, its rows read through today's exercises, without marking it
    /// opened; nil if there is none.
    public func workout(_ id: Workout.ID, weightUnit: WeightUnit) throws -> Workout? {
        var descriptor = FetchDescriptor<StoredWorkout>(predicate: #Predicate { $0.id == id })
        descriptor.fetchLimit = 1
        guard let stored = try modelContext.fetch(descriptor).first else { return nil }
        return try Self.workout(
            from: stored,
            exercises: exercises(weightUnit: weightUnit),
            weightUnit: weightUnit,
        )
    }

    /// Stores a built-in's customization in place of any it had; an empty one deletes it, but for
    /// its note and any setting a newer version changed that this one can't read
    /// (`StoredCustomization.write(_:at:)`), which only `clearCustomizations(_:)` clears.
    public func save(_ customization: Customization) throws {
        let id = customization.exerciseID
        guard let shipped = Exercise.builtIn(id: id) else { return }
        let stored = try storedCustomizations(of: id)
        guard !customization.isEmpty || !stored.isEmpty else { return }
        try saveOrRollback {
            try keepLoggedNames(
                of: id,
                named: name(of: shipped, customizedBy: stored.first),
                renamedTo: customization.applied(to: shipped.settings).name,
            )
            let target = stored.first ?? {
                let new = StoredCustomization(exerciseID: id)
                modelContext.insert(new)
                return new
            }()
            // One per built-in: any other sync left goes, its note kept on the one that stays.
            if let note = Self.note(of: stored) {
                target.update(\.note, to: note)
            }
            for extra in stored.dropFirst() {
                modelContext.delete(extra)
            }
            target.write(customization, at: .now)
            if target.holdsNothing {
                modelContext.delete(target)
            }
        }
    }

    /// Stores `note` as the built-in `id`'s, beside its customization, which it leaves as it
    /// is: a row is made for a note alone, and deleted once it holds neither. A created
    /// exercise's note saves with it (`save(_ created:)`).
    public func saveNote(_ note: String, ofBuiltIn id: String) throws {
        guard let shipped = Exercise.builtIn(id: id) else { return }
        let note = note.trimmedNote
        let stored = try storedCustomizations(of: id)
        guard let target = stored.first else {
            guard !note.isEmpty else { return }
            try saveOrRollback {
                let new = StoredCustomization(exerciseID: id)
                new.write(Customization(unchanged: shipped), at: .now)
                new.note = note
                new.editedAt = .now
                modelContext.insert(new)
            }
            return
        }
        try saveOrRollback {
            // An older row sync left keeps its changes but not a note to show through.
            for extra in stored.dropFirst() {
                extra.update(\.note, to: "")
            }
            if note.isEmpty, target.changed.isEmpty {
                modelContext.delete(target)
            } else if target.note != note {
                target.note = note
                target.editedAt = .now
            }
        }
    }

    /// Sets the built-in `id`'s settings as it shipped, so it reads so; its note stays, on the
    /// one row kept for it, and a row with no note is deleted.
    public func clearCustomizations(_ id: String) throws {
        let stored = try storedCustomizations(of: id)
        let shipped = Exercise.builtIn(id: id)
        try saveOrRollback {
            if let shipped {
                try keepLoggedNames(
                    of: id,
                    named: name(of: shipped, customizedBy: stored.first),
                    renamedTo: shipped.name,
                )
            }
            let note = Self.note(of: stored)
            // The latest row stays for the note, if there is one; every other goes.
            for extra in stored.dropFirst(note == nil ? 0 : 1) {
                modelContext.delete(extra)
            }
            if let note, let kept = stored.first {
                kept.changed = ""
                if let shipped {
                    kept.write(Customization(unchanged: shipped), at: .now)
                }
                kept.note = note
                kept.editedAt = .now
            }
        }
    }

    /// The note the latest edited of a built-in's rows, in that order, holds, or nil for none.
    static func note(of stored: [StoredCustomization]) -> String? {
        stored.lazy.map(\.note.trimmedNote).first { !$0.isEmpty }
    }

    /// The built-in `id`'s stored customizations, the latest edited first.
    private func storedCustomizations(of id: String) throws -> [StoredCustomization] {
        try modelContext.fetch(FetchDescriptor<StoredCustomization>(
            predicate: #Predicate { $0.exerciseID == id },
            sortBy: [SortDescriptor(\.editedAt, order: .reverse)],
        ))
    }

    /// The name `shipped` reads under `stored`, or as shipped with none.
    private func name(of shipped: Exercise, customizedBy stored: StoredCustomization?) -> String {
        stored.map { $0.customization.applied(to: shipped.settings).name } ?? shipped.name
    }

    /// Before the exercise `id`, now named `current` (nil when not yet stored), is renamed to
    /// `name`, gives each of its logged sets with no name (logged before V9 stored one) the name
    /// it reads now, so it keeps the name it was logged under. Saved with the rename.
    func keepLoggedNames(of id: String, named current: String?, renamedTo name: String) throws {
        guard let current, current != name else { return }
        let unnamed = try modelContext.fetch(FetchDescriptor<StoredLoggedSet>(
            predicate: #Predicate { $0.exerciseID == id && $0.exerciseName == nil },
        ))
        for set in unnamed {
            set.exerciseName = current
        }
    }

    /// Deletes the created exercise `id`, its comments, and every workout row that uses it, and
    /// takes it out of every progression, in one save. A workout left with nothing, no name and no
    /// rows, goes too, as a cleared one does; one left with a superset of one reads it as a plain
    /// row. Logged sets keep the exercise's id and name, so they still read.
    public func deleteExercise(_ id: String) throws {
        let exercises = try modelContext.fetch(FetchDescriptor<StoredExercise>(
            predicate: #Predicate { $0.id == id },
        ))
        let rows = try modelContext.fetch(FetchDescriptor<StoredWorkoutExercise>(
            predicate: #Predicate { $0.exerciseID == id },
        ))
        try saveOrRollback {
            for exercise in exercises {
                modelContext.delete(exercise)
            }
            try deleteLastNumbers(of: id)
            try deleteComments(on: id)
            try dropGoneFromProgressions()
            var touched: [StoredWorkout] = []
            for row in rows {
                if let workout = row.workout, !touched.contains(where: { $0 === workout }) {
                    touched.append(workout)
                }
                modelContext.delete(row)
            }
            for workout in touched {
                let left = (workout.exercises ?? []).filter { $0.exerciseID != id }
                if workout.holdsNothing(rowCount: left.count) {
                    modelContext.delete(workout)
                }
            }
        }
    }
}
