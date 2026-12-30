import Foundation
import SwiftData

/// V24's shape with what a created piece of equipment has (`CreatedEquipment.property`): an
/// optional field added to `StoredEquipment`, so a lightweight stage opens a V24 store with every
/// piece holding nothing. Only that model is declared again; the rest are V23's.
enum StoreSchemaV25: VersionedSchema {
    static let versionIdentifier = Schema.Version(25, 0, 0)
    static var models: [any PersistentModel.Type] {
        StoreSchemaV23.models + [StoredEquipment.self]
    }

    /// A piece of equipment someone created, as V24's, with what it has.
    @Model
    final class StoredEquipment {
        /// `Equipment.rawValue`, "equipment:" and a UUID.
        var id = ""
        var name = ""
        var createdAt = Date.distantPast
        /// `EquipmentProperty`'s raw value, "weight", or nil for none. A string, not a flag, so
        /// a later property needs no new shape; one this build doesn't know reads as none.
        var property: String?

        init(id: String) {
            self.id = id
        }
    }
}
