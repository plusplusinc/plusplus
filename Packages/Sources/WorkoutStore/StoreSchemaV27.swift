import Foundation
import SwiftData

/// V26's shape with Shuffle's pass carried through a change on Routine
/// (`WeekPlan.Shuffle.carried`): an optional field added to `StoredWeekPlan`, so a lightweight
/// stage opens a V26 store with every plan carrying nothing, its Shuffle read as before. Only that
/// model is declared again; the rest are V26's.
enum StoreSchemaV27: VersionedSchema {
    static let versionIdentifier = Schema.Version(27, 0, 0)
    static var models: [any PersistentModel.Type] {
        [
            StoreSchemaV26.StoredWorkout.self,
            StoreSchemaV26.StoredWorkoutExercise.self,
            StoreSchemaV21.StoredWorkoutSession.self,
            StoreSchemaV21.StoredLoggedSet.self,
            StoreSchemaV23.StoredExercise.self,
            StoreSchemaV23.StoredCustomization.self,
            StoreSchemaV25.StoredEquipment.self,
            StoredWeekPlan.self,
        ]
    }

    /// The week planned on Routine, as V20's, with the pass Shuffle carries.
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

        init(id: UUID) {
            self.id = id
        }
    }
}
