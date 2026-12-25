import Foundation
import SwiftData

/// V31's shape with fields for a ride's heart rate target, on a workout's row and among an
/// exercise's last numbers, and for the set jumped to, on a session. Each is optional, so a
/// lightweight stage opens a V31 store with every value it had and none of these. Those three
/// models are declared again, with the two they name, `StoredWorkout` and `StoredLoggedSet`; their
/// other fields are V30's.
enum StoreSchemaV32: VersionedSchema {
    static let versionIdentifier = Schema.Version(32, 0, 0)
    static var models: [any PersistentModel.Type] {
        [
            StoredWorkout.self,
            StoredWorkoutExercise.self,
            StoredWorkoutSession.self,
            StoredLoggedSet.self,
            StoreSchemaV23.StoredExercise.self,
            StoreSchemaV23.StoredCustomization.self,
            StoreSchemaV29.StoredEquipment.self,
            StoreSchemaV31.StoredWeekPlan.self,
            StoredLastNumbers.self,
        ]
    }

    /// A workout, the plan, as V30's.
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

    /// A workout's row, as V30's, with its heart rate target.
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

    /// One time through a workout, as V30's, with where the person jumped.
    @Model
    final class StoredWorkoutSession {
        var id = UUID()
        var workoutID: UUID?
        var workoutName = ""
        var startedAt = Date.distantPast
        var pausedAt: Date?
        var pausedSeconds = 0.0
        var endedAt: Date?
        @Relationship(deleteRule: .cascade, inverse: \StoredLoggedSet.workoutSession)
        var sets: [StoredLoggedSet]? = []
        // `Workout.count`: none unless the row, round, and start clock are all set.
        var countRowID: UUID?
        var countRound: Int?
        /// `Side`'s raw value; an unknown one reads as nil.
        var countSide: String?
        var countStartClock: Double?
        var countAdded = 0
        /// `WorkoutSession.pauses`, each resumed pause's start then end, in order; nil for a
        /// session from before V14. An odd count, or a pause ending before it starts, reads as
        /// none, and a save leaves it as it is.
        var pauseTimes: [Date]?
        /// `HealthActivity`'s raw value, worked out at Finish; nil before V14 or while in
        /// progress. An unknown one reads as nil, and a save leaves it as it is.
        var healthActivity: String?
        /// The id of the workout Apple Health saved for it. Read, never written by a save;
        /// `Store.markInHealth` writes it.
        var healthWorkoutID: UUID?
        // `WorkoutSession.ownNumbers`: none unless the row, the round, and a target or a weight
        // are set; each value nil where the set follows its plan's. Reps, seconds, and a distance
        // are apart, as on a row, so a number never changes meaning.
        var ownRowID: UUID?
        var ownRound: Int?
        /// `Side`'s raw value; an unknown one reads as nil.
        var ownSide: String?
        var ownReps: Int?
        var ownSeconds: Int?
        var ownDistance: Double?
        /// `DistanceUnit`'s raw value; set with `ownDistance`, or both nil.
        var ownDistanceUnit: String?
        var ownWeight: Double?
        /// `WeightUnit`'s raw value; set with `ownWeight`, or both nil.
        var ownWeightUnit: String?
        // The set jumped to: none unless the row and the round are set.
        var jumpRowID: UUID?
        var jumpRound: Int?
        /// `Side`'s raw value; an unknown one reads as nil.
        var jumpSide: String?

        init(id: UUID) {
            self.id = id
        }
    }

    /// A set done in a session, as V30's.
    @Model
    final class StoredLoggedSet {
        var id = UUID()
        var workoutSession: StoredWorkoutSession?
        var rowID: UUID?
        /// The exercise's `Exercise.id`, a built-in's slug or a created exercise's id.
        var exerciseID = ""
        /// The exercise's name when the set was logged; nil for a set logged before V9.
        var exerciseName: String?
        /// The order it was logged in: a relationship is unordered.
        var position = 0
        var round = 0
        /// `Side`'s raw value; nil for an exercise not done per side, and an unknown one reads
        /// as nil.
        var side: String?
        // As done. Reps, seconds, and a distance are apart, as on a row, so a number never
        // changes meaning.
        var reps: Int?
        var seconds: Int?
        var distance: Double?
        /// `DistanceUnit`'s raw value; set with `distance`, or both nil.
        var distanceUnit: String?
        var weight: Double?
        /// `WeightUnit`'s raw value; set with `weight`, or both nil.
        var weightUnit: String?
        // As planned when it was logged.
        var plannedReps: Int?
        var plannedSeconds: Int?
        var plannedDistance: Double?
        var plannedDistanceUnit: String?
        var plannedWeight: Double?
        var plannedWeightUnit: String?
        var loggedAt = Date.distantPast
        /// `LoggedSet.clockWhenLogged`; nil for a set logged before V11.
        var clockWhenLogged: Double?
        /// `LoggedSet.restAdjustment`.
        var restAdjustment = 0
        /// `LoggedSet.timeAdded`.
        var timeAdded = 0
        /// `LoggedSet.restSkippedAt`; nil for a rest not skipped, and for every set before V13.
        var restSkippedAt: Double?

        init(id: UUID) {
            self.id = id
        }
    }

    /// An exercise's numbers as last set in any workout, as V30's, with its heart rate target.
    @Model
    final class StoredLastNumbers {
        /// The exercise's `Exercise.id`.
        var exerciseID = ""
        var setAt = Date.distantPast
        // As a row's plan: each nil until first set, and each measure's apart, so a number keeps
        // its meaning if the exercise's measure changes.
        var sets: Int?
        var reps: Int?
        var seconds: Int?
        var distance: Double?
        /// `DistanceUnit`'s raw value; set with `distance`, or both nil.
        var distanceUnit: String?
        var weight: Double?
        /// `WeightUnit`'s raw value; set with `weight`, or both nil.
        var weightUnit: String?
        // Each set's own number, the first set's first; nil where every set was at the one above.
        var setReps: [Int]?
        var setSeconds: [Int]?
        /// In `distanceUnit`.
        var setDistances: [Double]?
        /// In `weightUnit`.
        var setWeights: [Double]?
        // As a row's.
        var heartRateZone: Int?
        var heartRateLow: Int?
        var heartRateHigh: Int?

        init(exerciseID: String) {
            self.exerciseID = exerciseID
        }
    }
}

typealias StoredLastNumbers = StoreSchemaV32.StoredLastNumbers
