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

    /// Stores `unit` as the built-in `piece`'s, or nothing for nil, so it follows the app's.
    public func save(_ unit: WeightUnit?, ofBuiltIn piece: Equipment) throws {
        let stored = try storedEquipment(piece)
        try saveOrRollback {
            // One row per built-in, kept only while it has a unit; any other sync left goes.
            for extra in stored.dropFirst(unit == nil ? 0 : 1) {
                modelContext.delete(extra)
            }
            guard let unit else { return }
            let target = stored.first ?? {
                let new = StoredEquipment(id: piece.rawValue)
                modelContext.insert(new)
                return new
            }()
            target.update(\.weightUnit, to: unit.rawValue)
        }
    }

    /// Every piece's name and unit, with `appWeightUnit` as the app's.
    func equipment(appWeightUnit: WeightUnit?) throws -> EquipmentList {
        let stored = try modelContext.fetch(FetchDescriptor<StoredEquipment>())
        let builtInUnits = stored.compactMap { row in
            let piece = Equipment(rawValue: row.id)
            return piece.isCreated ? nil : row.unit.map { (piece, $0) }
        }
        return EquipmentList(
            created: stored.map(\.created).filter(\.id.isCreated),
            builtInUnits: Dictionary(builtInUnits, uniquingKeysWith: { first, _ in first }),
            appWeightUnit: appWeightUnit,
        )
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
