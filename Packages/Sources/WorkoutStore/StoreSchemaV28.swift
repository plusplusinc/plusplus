import Foundation
import SwiftData

/// V27's shape with the numbers each exercise was last set at (`LastNumbers`), one model more, so
/// a lightweight stage opens a V27 store with none kept: what is stored there says when a workout
/// was edited, never which of its numbers was. Every other model is V27's.
enum StoreSchemaV28: VersionedSchema {
    static let versionIdentifier = Schema.Version(28, 0, 0)
    static var models: [any PersistentModel.Type] {
        StoreSchemaV27.models + [StoredLastNumbers.self]
    }

    /// An exercise's numbers as last set in any workout, apart from the workouts, so they stay
    /// once the row they were set on is deleted.
    @Model
    final class StoredLastNumbers {
        /// The exercise's `Exercise.id`.
        var exerciseID = ""
        var setAt = Date.distantPast
        // As a row's plan: each nil until first set, and reps and seconds apart, so a number
        // keeps its meaning if the exercise's measure changes.
        var sets: Int?
        var reps: Int?
        var seconds: Int?
        var weight: Double?
        /// `WeightUnit`'s raw value; set with `weight`, or both nil.
        var weightUnit: String?
        // Each set's own number, the first set's first; nil where every set was at the one above.
        var setReps: [Int]?
        var setSeconds: [Int]?
        /// In `weightUnit`.
        var setWeights: [Double]?

        init(exerciseID: String) {
            self.exerciseID = exerciseID
        }
    }
}

typealias StoredLastNumbers = StoreSchemaV28.StoredLastNumbers
