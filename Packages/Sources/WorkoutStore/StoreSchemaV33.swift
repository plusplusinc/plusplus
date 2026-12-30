import Foundation
import SwiftData

/// V32's shape with a routine of several subroutines: a row of the week plan is one, with a name
/// and a place, and a session keeps the one it counts for. Each field is optional or has a
/// default, so a lightweight stage opens a V32 store with its plan as it was, the first
/// subroutine, and every session stored for none, so it counts for each that has its workout.
/// Those two models are declared again, with the one the session names, `StoredLoggedSet`; the
/// rest are V32's.
enum StoreSchemaV33: VersionedSchema {
    static let versionIdentifier = Schema.Version(33, 0, 0)
    static var models: [any PersistentModel.Type] {
        [
            StoreSchemaV32.StoredWorkout.self,
            StoreSchemaV32.StoredWorkoutExercise.self,
            StoredWorkoutSession.self,
            StoredLoggedSet.self,
            StoreSchemaV23.StoredExercise.self,
            StoreSchemaV23.StoredCustomization.self,
            StoreSchemaV29.StoredEquipment.self,
            StoredWeekPlan.self,
            StoreSchemaV32.StoredLastNumbers.self,
        ]
    }

    /// One subroutine of the routine, as V31's week plan, with its name and place.
    @Model
    final class StoredWeekPlan {
        /// The subroutine's id.
        var id = UUID()
        /// The name typed; empty where none was.
        var name = ""
        /// Its place among the subroutines, in the order they were made.
        var position = 0
        /// Calendar weekday numbers, 1 (Sunday) to 7, joined by commas, ascending.
        var trainingDays = ""
        /// The workouts' ids in their order, joined by commas.
        var workoutOrder = ""
        var editedAt = Date.distantPast
        /// `Subroutine.Ordering`'s raw value; unknown reads as Loop.
        var ordering = Subroutine.Ordering.loop.rawValue
        /// As V20's (`StoredWeekPlan.subroutine`).
        var shuffleSeed: Int?
        var shuffleRound = 0
        var shuffleRoundStart: Date?
        /// `Subroutine.Shuffle.carried`, the ids joined by commas, empty for none left; nil for a
        /// draw that carries nothing, as every draw before V27.
        var shuffleCarried: String?
        // `Subroutine.times`, in minutes after midnight; one outside the day reads as not stored,
        // and a save leaves it as it is until that field changes.
        // Both are kept whatever `timeChoice` is.
        /// Nil reads as 6:00 AM (`WorkoutTimes.start`).
        var usualTime: Int?
        /// Each weekday's own time as "day:minutes", joined by commas, by day.
        var dayTimes = ""
        /// `WorkoutTimes.Choice`'s raw value; "none", from before there was always a time, and any
        /// other unknown read as Constant.
        var timeChoice = "none"

        init(id: UUID) {
            self.id = id
        }
    }

    /// One time through a workout, as V32's, with the subroutine it counts for.
    @Model
    final class StoredWorkoutSession {
        var id = UUID()
        var workoutID: UUID?
        var workoutName = ""
        /// `WorkoutSession.subroutineID`; nil for a session from before V33.
        var subroutineID: UUID?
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

    /// A set done in a session, as V32's.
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
}
