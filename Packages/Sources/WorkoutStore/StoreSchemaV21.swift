import Foundation
import SwiftData

/// V20's shape with a workout session's own numbers for the set whose turn it is
/// (`SetOwnNumbers`): fields added, all optional, so a lightweight stage opens a V20 store with
/// every session holding none. The session and its sets are declared again, since each names
/// the other in its relationship; their fields are V15's.
enum StoreSchemaV21: VersionedSchema {
    static let versionIdentifier = Schema.Version(21, 0, 0)
    static var models: [any PersistentModel.Type] {
        [
            StoreSchemaV16.StoredWorkout.self,
            StoreSchemaV16.StoredWorkoutExercise.self,
            StoredWorkoutSession.self,
            StoredLoggedSet.self,
            StoreSchemaV15.StoredExercise.self,
            RoutineSchemaV10.StoredCustomization.self,
            StoreSchemaV20.StoredWeekPlan.self,
        ]
    }

    /// One time through a workout, as V15's, with its own numbers.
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
        // `WorkoutSession.ownNumbers`: none unless the row, the round, and reps, a time, or a
        // weight are set; each value nil where the set follows its plan's. Reps and seconds
        // are apart, as on a row, so a number never changes meaning.
        var ownRowID: UUID?
        var ownRound: Int?
        /// `Side`'s raw value; an unknown one reads as nil.
        var ownSide: String?
        var ownReps: Int?
        var ownSeconds: Int?
        var ownWeight: Double?
        /// `WeightUnit`'s raw value; set with `ownWeight`, or both nil.
        var ownWeightUnit: String?

        init(id: UUID) {
            self.id = id
        }
    }

    /// A set done in a session, as V15's.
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
        // As done. Reps and seconds are apart, as on a row, so a number never changes meaning.
        var reps: Int?
        var seconds: Int?
        var weight: Double?
        /// `WeightUnit`'s raw value; set with `weight`, or both nil.
        var weightUnit: String?
        // As planned when it was logged.
        var plannedReps: Int?
        var plannedSeconds: Int?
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
}
