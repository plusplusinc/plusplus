import Foundation
import SwiftData

/// The model V31 declared that V32 stores. V31 itself no longer opens (`StoreMigrationPlan`); its
/// name stays because V32, which never changes, uses it.
enum StoreSchemaV31 {
    /// The week planned on Routine, with its workouts' times.
    @Model
    final class StoredWeekPlan {
        var id = UUID()
        /// Calendar weekday numbers, 1 (Sunday) to 7, joined by commas, ascending.
        var trainingDays = ""
        /// The workouts' ids in their order, joined by commas.
        var workoutOrder = ""
        var editedAt = Date.distantPast
        /// `Subroutine.Ordering`'s raw value; unknown reads as Loop.
        var ordering = Subroutine.Ordering.loop.rawValue
        /// The draw's seed (`StoredWeekPlan.subroutine`).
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
}
