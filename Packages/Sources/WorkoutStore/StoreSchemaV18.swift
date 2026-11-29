import Foundation
import SwiftData

/// V17's shape and the week plan, `StoredWeekPlan`: a model added beside the others, so a
/// lightweight stage opens a V17 store unchanged, with no plan.
enum StoreSchemaV18: VersionedSchema {
    static let versionIdentifier = Schema.Version(18, 0, 0)
    static var models: [any PersistentModel.Type] {
        StoreSchemaV17.models + [StoredWeekPlan.self]
    }

    /// The week planned on Week (`WeekPlan`). One is kept; with two, as sync could leave, the
    /// latest edited counts. Lists are text, joined by commas, as `StoredExercise`'s sets are.
    @Model
    final class StoredWeekPlan {
        var id = UUID()
        /// Calendar weekday numbers, 1 (Sunday) to 7, joined by commas, ascending.
        var trainingDays = ""
        /// The workouts' ids in their order, joined by commas.
        var workoutOrder = ""
        /// When the plan started (`WeekPlan.startedAt`); nil while it lacks a day or a workout.
        var startedAt: Date?
        var editedAt = Date.distantPast

        init(id: UUID) {
            self.id = id
        }
    }
}

typealias StoredWeekPlan = StoreSchemaV18.StoredWeekPlan

extension StoredWeekPlan {
    /// The plan as stored; a day or id this build can't read is left out.
    var weekPlan: WeekPlan {
        WeekPlan(
            trainingDays: Set(trainingDays.split(separator: ",").compactMap { Int($0) }),
            order: workoutOrder.split(separator: ",").compactMap { UUID(uuidString: String($0)) },
            startedAt: startedAt,
        )
    }

    /// Sets only the fields that changed.
    func write(_ plan: WeekPlan) {
        update(
            \.trainingDays,
            to: plan.trainingDays.sorted().map(String.init).joined(separator: ","),
        )
        update(\.workoutOrder, to: plan.order.map(\.uuidString).joined(separator: ","))
        update(\.startedAt, to: plan.startedAt)
    }
}
