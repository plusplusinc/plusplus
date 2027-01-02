import Foundation
import SwiftData

/// V34's shape with the comments written on exercises. They are a model of their own, tied to
/// nothing else stored, so a lightweight stage opens a V34 store with none; the rest are V34's.
enum StoreSchemaV35: VersionedSchema {
    static let versionIdentifier = Schema.Version(35, 0, 0)
    static var models: [any PersistentModel.Type] {
        StoreSchemaV34.models + [StoredExerciseComment.self]
    }

    /// One comment on an exercise.
    @Model
    final class StoredExerciseComment {
        var id = UUID()
        /// The exercise's `Exercise.id`, a built-in's slug or a created exercise's id.
        var exerciseID = ""
        /// Trimmed; never saved empty.
        var text = ""
        var writtenAt = Date.distantPast
        /// The workout session it was written during, which may be gone; nil when none was in
        /// progress.
        var workoutSessionID: UUID?

        init(id: UUID) {
            self.id = id
        }
    }
}
