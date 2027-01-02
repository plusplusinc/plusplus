import Foundation
import SwiftData

/// V36's shape with the progressions someone made or changed. They are a model of their own, tied
/// to nothing else stored, so a lightweight stage opens a V36 store with none: until one is
/// changed it reads from the app, and a created exercise's place in it from its name. The rest
/// are V36's.
enum StoreSchemaV37: VersionedSchema {
    static let versionIdentifier = Schema.Version(37, 0, 0)
    static var models: [any PersistentModel.Type] {
        StoreSchemaV36.models + [StoredProgression.self]
    }

    /// A progression someone made, or what they changed of one of the app's (`ProgressionChange`).
    @Model
    final class StoredProgression {
        /// A built-in's slug, "push-ups", or "progression:" and a UUID.
        var id = ""
        /// The name someone set. Empty until they set one, while it is named for its exercises,
        /// and always for one of the app's.
        var name = ""
        /// `Exercise.id`s, easiest first, joined by commas, which none of them has. A string, not
        /// an array, which SwiftData would store, and CloudKit sync, as opaque bytes.
        var exerciseIDs = ""
        /// The `Exercise.id`s taken out of one of the app's, which its rules would put back,
        /// joined as `exerciseIDs`.
        var removedIDs = ""
        /// Of two alike with no name set, the earlier made keeps the name without a number.
        var createdAt = Date.distantPast
        /// The latest counts, should sync leave two for one id.
        var editedAt = Date.distantPast

        init(id: String) {
            self.id = id
        }
    }
}
