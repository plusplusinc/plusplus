import Foundation
import SwiftData

extension Store {
    /// Stores a piece of equipment someone created, or renames the one with its id.
    public func save(_ equipment: CreatedEquipment) throws {
        let stored = try storedEquipment(equipment.id)
        try saveOrRollback {
            let target = stored.first ?? {
                let new = StoredEquipment(id: equipment.id.rawValue)
                modelContext.insert(new)
                return new
            }()
            for extra in stored.dropFirst() {
                extra.update(\.name, to: equipment.name)
            }
            target.write(equipment)
        }
    }

    /// Deletes the created piece `id` and takes it off every exercise that uses it, in one
    /// save: a created exercise's equipment, and a built-in's customization, recomputed against
    /// how it shipped (`Customization.removing(_:)`), so one left as shipped no longer changes
    /// its equipment, and a row left changing nothing, with no note, is deleted.
    public func deleteEquipment(_ id: Equipment) throws {
        let pieces = try storedEquipment(id)
        let exercises = try modelContext.fetch(FetchDescriptor<StoredExercise>())
        let customizations = try modelContext.fetch(FetchDescriptor<StoredCustomization>())
        try saveOrRollback {
            for piece in pieces {
                modelContext.delete(piece)
            }
            for exercise in exercises {
                var equipment = Set<Equipment>(stored: exercise.equipment)
                if equipment.remove(id) != nil {
                    exercise.equipment = equipment.stored
                }
            }
            for stored in customizations
                where Set<Equipment>(stored: stored.equipment).contains(id)
            {
                if let removed = stored.customization.removing(id) {
                    stored.write(removed, at: .now)
                } else if !stored.note.trimmedNote.isEmpty,
                          let shipped = Exercise.builtIn(id: stored.exerciseID)
                {
                    stored.write(Customization(unchanged: shipped), at: .now)
                } else {
                    modelContext.delete(stored)
                }
            }
        }
    }

    /// The stored rows of the piece `id`, the earliest made first; more than one only as sync
    /// could leave.
    private func storedEquipment(_ id: Equipment) throws -> [StoredEquipment] {
        let rawValue = id.rawValue
        return try modelContext.fetch(FetchDescriptor<StoredEquipment>(
            predicate: #Predicate { $0.id == rawValue },
            sortBy: [SortDescriptor(\.createdAt)],
        ))
    }
}
