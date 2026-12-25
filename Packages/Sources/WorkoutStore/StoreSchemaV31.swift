import Foundation
import SwiftData

/// V30's shape with the times workouts start (`WorkoutTimes`) on the week plan. Each field is
/// optional or has a default, so a lightweight stage opens a V30 store with its plan as it was and
/// no time set. Only that model is declared again; the rest are V30's.
enum StoreSchemaV31: VersionedSchema {
    static let versionIdentifier = Schema.Version(31, 0, 0)
    static var models: [any PersistentModel.Type] {
        [
            StoreSchemaV30.StoredWorkout.self,
            StoreSchemaV30.StoredWorkoutExercise.self,
            StoreSchemaV30.StoredWorkoutSession.self,
            StoreSchemaV30.StoredLoggedSet.self,
            StoreSchemaV23.StoredExercise.self,
            StoreSchemaV23.StoredCustomization.self,
            StoreSchemaV29.StoredEquipment.self,
            StoredWeekPlan.self,
            StoreSchemaV30.StoredLastNumbers.self,
        ]
    }

    /// The week planned on Routine, as V27's, with its workouts' times.
    @Model
    final class StoredWeekPlan {
        var id = UUID()
        /// Calendar weekday numbers, 1 (Sunday) to 7, joined by commas, ascending.
        var trainingDays = ""
        /// The workouts' ids in their order, joined by commas.
        var workoutOrder = ""
        var editedAt = Date.distantPast
        /// `WeekPlan.Ordering`'s raw value; unknown reads as Loop.
        var ordering = WeekPlan.Ordering.loop.rawValue
        /// As V20's (`StoredWeekPlan.weekPlan`).
        var shuffleSeed: Int?
        var shuffleRound = 0
        var shuffleRoundStart: Date?
        /// `WeekPlan.Shuffle.carried`, the ids joined by commas, empty for none left; nil for a
        /// draw that carries nothing, as every draw before V27.
        var shuffleCarried: String?
        // `WeekPlan.times`, in minutes after midnight; one outside the day reads as none, and a
        // save leaves it as it is until that field changes.
        // Both are kept whatever `timeChoice` is.
        var usualTime: Int?
        /// Each weekday's own time as "day:minutes", joined by commas, by day.
        var dayTimes = ""
        /// `WorkoutTimes.Choice`'s raw value; unknown reads as None.
        var timeChoice = WorkoutTimes.Choice.none.rawValue

        init(id: UUID) {
            self.id = id
        }
    }
}
