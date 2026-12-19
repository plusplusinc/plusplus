import Foundation
import SwiftData

/// V21's shape with an exercise's note (`Exercise.note`): a field added, with a default, to a
/// created exercise and to a built-in's customization, so a lightweight stage opens a V21 store
/// with every note empty. Both are declared again, their fields V15's and V10's; neither has a
/// relationship, so nothing else is.
enum StoreSchemaV22: VersionedSchema {
    static let versionIdentifier = Schema.Version(22, 0, 0)
    static var models: [any PersistentModel.Type] {
        [
            StoreSchemaV16.StoredWorkout.self,
            StoreSchemaV16.StoredWorkoutExercise.self,
            StoreSchemaV21.StoredWorkoutSession.self,
            StoreSchemaV21.StoredLoggedSet.self,
            StoredExercise.self,
            StoredCustomization.self,
            StoreSchemaV20.StoredWeekPlan.self,
        ]
    }

    /// An exercise someone created, as V15's, with its note.
    @Model
    final class StoredExercise {
        /// The id a row stores, `CreatedExercise.id`.
        var id = ""
        var name = ""
        /// `MuscleGroup`'s raw values, joined by commas in declaration order, as `equipment`'s
        /// are. V15's rename, kept as it was so the stage reads the same column.
        @Attribute(originalName: "muscleGroup")
        var muscleGroups = ""
        /// `Equipment`'s raw values, joined by commas in display order (`Set.stored`).
        var equipment = ""
        /// `Measure`'s raw value.
        var measure = "reps"
        var isPerSide = false
        var createdAt = Date.distantPast
        /// `Exercise.note`, trimmed; empty for none.
        var note = ""

        init(id: String) {
            self.id = id
        }
    }

    /// A built-in's customization, as V10's, with its note: a row may hold a note and nothing
    /// changed, which reads as no customization and holds the built-in's settings as it
    /// shipped (`Customization(unchanged:)`).
    @Model
    final class StoredCustomization {
        /// The built-in's slug.
        var exerciseID = ""
        /// `Customization.Setting`'s raw values, joined by commas: the settings that count.
        var changed = ""
        var name = ""
        /// `MuscleGroup`'s raw values, joined by commas (`Set.stored`).
        var muscleGroups = ""
        /// `Equipment`'s raw values, joined by commas (`Set.stored`).
        var equipment = ""
        /// `Measure`'s raw value.
        var measure = "reps"
        var isPerSide = false
        /// When it last changed, its note included, so the latest wins if sync leaves two for
        /// one built-in.
        var editedAt = Date.distantPast
        /// `Exercise.note`, trimmed; empty for none.
        var note = ""

        init(exerciseID: String) {
            self.exerciseID = exerciseID
        }
    }
}
