import Foundation
import SwiftData

/// The model V29 declared that every version since stores. V29 itself no longer opens
/// (`StoreMigrationPlan`); its name stays because V32 and V33, which never change, use it.
enum StoreSchemaV29 {
    /// A piece of equipment someone created; or a built-in someone set a unit for, which has a row
    /// for that alone: its slug and its unit, no name or date.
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
        update(\.property, to: created.property)
        update(\.weightUnit, to: created.weightUnit)
    }
}
