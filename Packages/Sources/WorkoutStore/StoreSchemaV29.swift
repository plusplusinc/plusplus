import Foundation
import SwiftData

/// V28's shape with the unit a piece of equipment weighs in (`EquipmentList.ownWeightUnit(of:)`):
/// an optional field added to `StoredEquipment`, so a lightweight stage opens a V28 store with
/// every piece following the app's unit. Only that model is declared again; the rest are V28's.
enum StoreSchemaV29: VersionedSchema {
    static let versionIdentifier = Schema.Version(29, 0, 0)
    static var models: [any PersistentModel.Type] {
        [
            StoreSchemaV26.StoredWorkout.self,
            StoreSchemaV26.StoredWorkoutExercise.self,
            StoreSchemaV21.StoredWorkoutSession.self,
            StoreSchemaV21.StoredLoggedSet.self,
            StoreSchemaV23.StoredExercise.self,
            StoreSchemaV23.StoredCustomization.self,
            StoredEquipment.self,
            StoreSchemaV27.StoredWeekPlan.self,
            StoreSchemaV28.StoredLastNumbers.self,
        ]
    }

    /// A piece of equipment someone created, as V25's, with its unit; or a built-in someone set a
    /// unit for, which has a row for that alone: its slug and its unit, no name or date.
    @Model
    final class StoredEquipment {
        /// `Equipment.rawValue`: "equipment:" and a UUID, or a built-in's slug.
        var id = ""
        var name = ""
        var createdAt = Date.distantPast
        /// `EquipmentProperty`'s raw value, "weight", or nil for none. A string, not a flag, so
        /// a later property needs no new shape; one this build doesn't know reads as none.
        var property: String?
        /// `WeightUnit`'s raw value; nil, or one this build doesn't know, follows the app's.
        var weightUnit: String?

        init(id: String) {
            self.id = id
        }
    }
}

typealias StoredEquipment = StoreSchemaV29.StoredEquipment

extension StoredEquipment {
    var created: CreatedEquipment {
        CreatedEquipment(
            id: Equipment(rawValue: id),
            name: name,
            createdAt: createdAt,
            property: property.flatMap(EquipmentProperty.init(rawValue:)),
            weightUnit: unit,
        )
    }

    var unit: WeightUnit? {
        weightUnit.flatMap(WeightUnit.init(rawValue:))
    }

    /// Sets only the fields that changed, so an unchanged piece stays clean, and a property or a
    /// unit this build doesn't know stays while the piece's own reads the same.
    func write(_ created: CreatedEquipment) {
        update(\.name, to: created.name)
        update(\.createdAt, to: created.createdAt)
        if property.flatMap(EquipmentProperty.init(rawValue:)) != created.property {
            property = created.property?.rawValue
        }
        if unit != created.weightUnit {
            weightUnit = created.weightUnit?.rawValue
        }
    }
}
