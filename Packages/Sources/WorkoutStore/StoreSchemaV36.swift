import Foundation
import SwiftData

/// V35's shape with a workout's sections: their ids and names on the workout, and the one each
/// row is in. Each field is optional, so a lightweight stage opens a V35 store with every workout
/// as it was, without sections. Those two models are declared again; the rest are V35's.
enum StoreSchemaV36: VersionedSchema {
    static let versionIdentifier = Schema.Version(36, 0, 0)
    static var models: [any PersistentModel.Type] {
        [
            StoredWorkout.self,
            StoredWorkoutExercise.self,
            StoreSchemaV33.StoredWorkoutSession.self,
            StoreSchemaV33.StoredLoggedSet.self,
            StoreSchemaV34.StoredExercise.self,
            StoreSchemaV23.StoredCustomization.self,
            StoreSchemaV29.StoredEquipment.self,
            StoreSchemaV33.StoredWeekPlan.self,
            StoreSchemaV32.StoredLastNumbers.self,
            StoreSchemaV35.StoredExerciseComment.self,
        ]
    }

    /// A workout, the plan, as V32's, with its sections.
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
        // Its sections (`Workout.sections`), in order, as their ids and, in step, their names, an
        // unnamed one's empty. Both nil in a workout without sections, and for every one from
        // before V36. Names short of the ids read as unnamed, and any past them are ignored.
        var sectionIDs: [UUID]?
        var sectionNames: [String]?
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

    /// A workout's row, as V32's, with the section it is in.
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
        // The row's plan. Nil means never stored, read as the exercise's default. Reps, seconds,
        // and a distance are apart so a stored number never changes meaning if a measure does.
        var sets: Int?
        var reps: Int?
        var seconds: Int?
        var distance: Double?
        /// `DistanceUnit`'s raw value; set with `distance`, or both nil.
        var distanceUnit: String?
        var weight: Double?
        /// `WeightUnit`'s raw value; set with `weight`, or both nil.
        var weightUnit: String?
        // Each set's own number, the first set's first, kept while its flag is off; nil until
        // the value was first made Variable. Past the row's sets, the numbers of sets taken away,
        // for when they come back.
        var setReps: [Int]?
        var setSeconds: [Int]?
        /// In `distanceUnit`.
        var setDistances: [Double]?
        /// In `weightUnit`.
        var setWeights: [Double]?
        // Whether each set is planned at its own number, above, or every set at the row's.
        var isRepsVariable = false
        var isSecondsVariable = false
        var isDistanceVariable = false
        var isWeightVariable = false
        // A ride's heart rate target: a zone's number, 0 for off, or a low and a high in beats a
        // minute.
        var heartRateZone: Int?
        var heartRateLow: Int?
        var heartRateHigh: Int?
        /// The superset the row is in, shared with the rows next to it in it; nil for a plain
        /// row.
        var supersetID: UUID?
        /// The section the row is in, one of its workout's `sectionIDs`; nil in a workout without
        /// sections. Nil or unknown in one with them reads as the row above's, or the first
        /// (`Workout.normalizeSections()`).
        var sectionID: UUID?
        /// The row's own rest after each set, in seconds: the last set by hand, kept while its
        /// rest is automatic so turning that off brings it back; nil if never set.
        var rest: Int?
        /// Whether the row's rest follows its target.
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
