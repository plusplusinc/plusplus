import Foundation
import SwiftData

/// V23's shape with the pieces of equipment someone created (`CreatedEquipment`): one model
/// added, so a lightweight stage opens a V23 store with none. V23's models are unchanged, and
/// none is declared again: an exercise names a created piece by its id in the equipment field it
/// already has (`Set<Equipment>.stored`).
enum StoreSchemaV24: VersionedSchema {
    static let versionIdentifier = Schema.Version(24, 0, 0)
    static var models: [any PersistentModel.Type] {
        StoreSchemaV23.models + [StoredEquipment.self]
    }

    /// A piece of equipment someone created.
    @Model
    final class StoredEquipment {
        /// `Equipment.rawValue`, "equipment:" and a UUID.
        var id = ""
        var name = ""
        var createdAt = Date.distantPast

        init(id: String) {
            self.id = id
        }
    }
}
