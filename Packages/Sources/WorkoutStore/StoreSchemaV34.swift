import Foundation
import SwiftData

/// V33's shape with how many dumbbells an exercise someone created uses. The field is optional,
/// so a lightweight stage opens a V33 store with every one unset, which reads as it did. That
/// model is declared again; the rest are V33's.
enum StoreSchemaV34: VersionedSchema {
    static let versionIdentifier = Schema.Version(34, 0, 0)
    static var models: [any PersistentModel.Type] {
        [
            StoreSchemaV32.StoredWorkout.self,
            StoreSchemaV32.StoredWorkoutExercise.self,
            StoreSchemaV33.StoredWorkoutSession.self,
            StoreSchemaV33.StoredLoggedSet.self,
            StoredExercise.self,
            StoreSchemaV23.StoredCustomization.self,
            StoreSchemaV29.StoredEquipment.self,
            StoreSchemaV33.StoredWeekPlan.self,
            StoreSchemaV32.StoredLastNumbers.self,
        ]
    }

    /// An exercise someone created, as V23's, with its dumbbells.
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
        /// `Dumbbells`' raw value; nil until chosen, and for every exercise from before V34.
        var dumbbells: String?
        var createdAt = Date.distantPast
        /// `Exercise.note`, trimmed; empty for none.
        var note = ""
        /// `ExerciseKind`'s raw value.
        var kind = "strength"

        init(id: String) {
            self.id = id
        }
    }
}
