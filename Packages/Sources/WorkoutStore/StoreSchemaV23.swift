import Foundation
import SwiftData

/// V22's shape with an exercise's kind (`ExerciseSettings.kind`): a field added, with a
/// default, to a created exercise and to a built-in's customization, so a lightweight stage
/// opens a V22 store with every created exercise Strength and no customization changing a kind.
/// Both are declared again, their fields V22's; neither has a relationship, so nothing else is.
enum StoreSchemaV23: VersionedSchema {
    static let versionIdentifier = Schema.Version(23, 0, 0)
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

    /// An exercise someone created, as V22's, with its kind.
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
        /// `ExerciseKind`'s raw value.
        var kind = "strength"

        init(id: String) {
            self.id = id
        }
    }

    /// A built-in's customization, as V22's, with its kind, which counts only while `changed`
    /// names it.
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
        /// `ExerciseKind`'s raw value.
        var kind = "strength"

        init(exerciseID: String) {
            self.exerciseID = exerciseID
        }
    }
}
