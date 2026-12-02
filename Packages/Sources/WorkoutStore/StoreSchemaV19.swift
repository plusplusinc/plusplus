import Foundation
import SwiftData

/// V18's shape with the week plan's Loop or Shuffle and Shuffle's draw: fields added with
/// defaults, so a lightweight stage opens a V18 store with every plan on Loop and no draw.
enum StoreSchemaV19: VersionedSchema {
    static let versionIdentifier = Schema.Version(19, 0, 0)
    static var models: [any PersistentModel.Type] {
        StoreSchemaV17.models + [StoredWeekPlan.self]
    }

    /// The week planned on Routine (`WeekPlan`). One is kept; with two, as sync could leave, the
    /// latest edited counts. Lists are text, joined by commas, as `StoredExercise`'s sets are.
    @Model
    final class StoredWeekPlan {
        var id = UUID()
        /// Calendar weekday numbers, 1 (Sunday) to 7, joined by commas, ascending.
        var trainingDays = ""
        /// The workouts' ids in their order, joined by commas.
        var workoutOrder = ""
        /// When the plan started, as V18 kept it. No longer read or written: a plan counts every
        /// finish of a workout in its order. Kept so a store already at this version still opens.
        var startedAt: Date?
        var editedAt = Date.distantPast
        /// `WeekPlan.Ordering`'s raw value; unknown reads as Loop.
        var ordering = WeekPlan.Ordering.loop.rawValue
        /// Shuffle's seed's bits (`WeekPlan.seed`), nil until the store first reads or saves a
        /// plan with one, Shuffle chosen or not; then its draw (`WeekPlan.Shuffle`): its salt,
        /// `noDraw` before Shuffle was ever chosen, and where its picks are counted from, nil
        /// from the plan's start. With no seed there is no draw.
        var shuffleSeed: Int?
        var shuffleRound = 0
        var shuffleRoundStart: Date?

        init(id: UUID) {
            self.id = id
        }
    }
}

typealias StoredWeekPlan = StoreSchemaV19.StoredWeekPlan

extension StoredWeekPlan {
    /// `shuffleRound` with a seed and no draw: Shuffle never chosen.
    static let noDraw = -1

    /// The plan as stored; a day or id this build can't read is left out.
    var weekPlan: WeekPlan {
        let seed = shuffleSeed.map { UInt64(bitPattern: Int64($0)) }
        return WeekPlan(
            trainingDays: Set(trainingDays.split(separator: ",").compactMap { Int($0) }),
            order: workoutOrder.split(separator: ",").compactMap { UUID(uuidString: String($0)) },
            ordering: WeekPlan.Ordering(rawValue: ordering) ?? .loop,
            seed: seed,
            shuffle: seed.flatMap { seed in
                shuffleRound < 0 ? nil : WeekPlan.Shuffle(
                    seed: seed,
                    round: shuffleRound,
                    roundStart: shuffleRoundStart,
                )
            },
        )
    }

    /// Sets only the fields that changed. A plan with no seed keeps the one stored.
    func write(_ plan: WeekPlan) {
        update(
            \.trainingDays,
            to: plan.trainingDays.sorted().map(String.init).joined(separator: ","),
        )
        update(\.workoutOrder, to: plan.order.map(\.uuidString).joined(separator: ","))
        update(\.ordering, to: plan.ordering.rawValue)
        if let seed = plan.seed {
            update(\.shuffleSeed, to: Int(Int64(bitPattern: seed)))
        }
        update(\.shuffleRound, to: plan.shuffle?.round ?? Self.noDraw)
        update(\.shuffleRoundStart, to: plan.shuffle?.roundStart)
    }
}
