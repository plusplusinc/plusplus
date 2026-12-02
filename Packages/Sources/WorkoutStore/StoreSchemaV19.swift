import Foundation
import SwiftData

/// V18's shape with the week plan's Loop or Shuffle and Shuffle's draw: fields added with
/// defaults, so a lightweight stage opens a V18 store with every plan on Loop and no draw.
enum StoreSchemaV19: VersionedSchema {
    static let versionIdentifier = Schema.Version(19, 0, 0)
    static var models: [any PersistentModel.Type] {
        StoreSchemaV17.models + [StoredWeekPlan.self]
    }

    /// The week planned on Routine (`WeekPlan`), as V18's with its ordering and draw.
    @Model
    final class StoredWeekPlan {
        var id = UUID()
        var trainingDays = ""
        var workoutOrder = ""
        var startedAt: Date?
        var editedAt = Date.distantPast
        var ordering = WeekPlan.Ordering.loop.rawValue
        var shuffleSeed: Int?
        var shuffleRound = 0
        var shuffleRoundStart: Date?

        init(id: UUID) {
            self.id = id
        }
    }
}
