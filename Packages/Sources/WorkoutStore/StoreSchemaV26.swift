import Foundation
import SwiftData

/// V25's shape with each set's own planned numbers (`ExercisePlan.repsBySet` and its like):
/// fields added to a row, each optional or with a default, so a lightweight stage opens a V25
/// store with every row Constant at the numbers it had. The workout and its rows are declared
/// again, since each names the other in its relationship; their other fields are V16's.
enum StoreSchemaV26: VersionedSchema {
    static let versionIdentifier = Schema.Version(26, 0, 0)
    static var models: [any PersistentModel.Type] {
        [
            StoredWorkout.self,
            StoredWorkoutExercise.self,
            StoreSchemaV21.StoredWorkoutSession.self,
            StoreSchemaV21.StoredLoggedSet.self,
            StoreSchemaV23.StoredExercise.self,
            StoreSchemaV23.StoredCustomization.self,
            StoreSchemaV20.StoredWeekPlan.self,
            StoreSchemaV25.StoredEquipment.self,
        ]
    }

    /// A workout, the plan, as V16's.
    @Model
    final class StoredWorkout {
        var id = UUID()
        /// Empty when unnamed.
        var name = ""
        /// When the name or the rows last changed: the launch rule opens the latest.
        var editedAt = Date.distantPast
        /// When the workout was last opened. Apart from `editedAt`, so an open is never mistaken
        /// for an edit.
        var openedAt = Date.distantPast
        /// When the workout was last used: opened or edited, whichever came later.
        var recency: Date {
            max(editedAt, openedAt)
        }

        @Relationship(deleteRule: .cascade, inverse: \StoredWorkoutExercise.workout)
        var exercises: [StoredWorkoutExercise]? = []

        init(id: UUID) {
            self.id = id
        }
    }

    /// A workout's row, as V16's, with its sets' own numbers.
    @Model
    final class StoredWorkoutExercise {
        /// The row's own identity, so duplicates of an exercise stay apart.
        var id = UUID()
        /// The exercise's `Exercise.id`, a built-in's slug or a created exercise's id, resolved
        /// through `ExerciseList.exercise(id:)`.
        var exerciseID = ""
        /// A relationship is unordered, so the row carries its place.
        var position = 0
        var workout: StoredWorkout?
        // The row's plan. Nil means never stored, read as the exercise's default. Reps and
        // seconds are apart so a stored number never changes meaning if a measure does.
        var sets: Int?
        var reps: Int?
        var seconds: Int?
        var weight: Double?
        /// `WeightUnit`'s raw value; set with `weight`, or both nil.
        var weightUnit: String?
        // Each set's own number, the first set's first, kept while its flag is off; nil until
        // the value was first made Variable. Past the row's sets, the numbers of sets taken away,
        // for when they come back.
        var setReps: [Int]?
        var setSeconds: [Int]?
        /// In `weightUnit`.
        var setWeights: [Double]?
        // Whether each set is planned at its own number, above, or every set at the row's.
        var isRepsVariable = false
        var isSecondsVariable = false
        var isWeightVariable = false
        /// The superset the row is in, shared with the rows next to it in it; nil for a plain
        /// row.
        var supersetID: UUID?
        /// The row's own rest after each set, in seconds: the last set by hand, kept while its
        /// rest is automatic so turning that off brings it back; nil if never set.
        var rest: Int?
        /// Whether the row's rest follows its reps or time.
        var isRestAuto = true
        /// Its superset's rest after each round, in seconds, the same on every member: the last
        /// set by hand; nil if never, and on a plain row.
        var roundRest: Int?
        /// Whether its superset's rest follows its members, the same on every member.
        var isRoundRestAuto = true

        init(id: UUID, exerciseID: String, position: Int) {
            self.id = id
            self.exerciseID = exerciseID
            self.position = position
        }
    }
}
