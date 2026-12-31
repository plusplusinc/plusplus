import Foundation
import SwiftData

/// The two models V23 declared that every version since stores. V23 itself no longer opens
/// (`StoreMigrationPlan`); its name stays because V32 and V33, which never change, use it.
enum StoreSchemaV23 {
    /// An exercise someone created.
    @Model
    final class StoredExercise {
        /// The id a row stores, `CreatedExercise.id`.
        var id = ""
        var name = ""
        /// `MuscleGroup`'s raw values, joined by commas in declaration order, as `equipment`'s
        /// are. The original name is part of the shape as shipped, so it stays.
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

    /// A built-in's customization. Its kind counts only while `changed` names it.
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
