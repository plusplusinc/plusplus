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

typealias StoredWeekPlan = StoreSchemaV27.StoredWeekPlan

extension StoredWeekPlan {
    /// `shuffleRound` with a seed and no draw: Shuffle never chosen.
    static let noDraw = -1

    /// The plan as stored; a day or id this build can't read is left out.
    var weekPlan: WeekPlan {
        let seed = shuffleSeed.map { UInt64(bitPattern: Int64($0)) }
        return WeekPlan(
            trainingDays: Set(trainingDays.split(separator: ",").compactMap { Int($0) }),
            order: Self.ids(workoutOrder),
            ordering: WeekPlan.Ordering(rawValue: ordering) ?? .loop,
            seed: seed,
            shuffle: seed.flatMap { seed in
                shuffleRound < 0 ? nil : WeekPlan.Shuffle(
                    seed: seed,
                    round: shuffleRound,
                    roundStart: shuffleRoundStart,
                    carried: shuffleCarried.map(Self.ids),
                )
            },
        )
    }

    /// Sets only the fields that changed. A plan with no seed keeps the one stored, and an
    /// ordering this build can't read stays until Shuffle is chosen here.
    func write(_ plan: WeekPlan) {
        update(
            \.trainingDays,
            to: plan.trainingDays.sorted().map(String.init).joined(separator: ","),
        )
        update(\.workoutOrder, to: Self.joined(plan.order))
        update(\.ordering, to: plan.ordering, unreadAs: .loop)
        if let seed = plan.seed {
            update(\.shuffleSeed, to: Int(Int64(bitPattern: seed)))
        }
        update(\.shuffleRound, to: plan.shuffle?.round ?? Self.noDraw)
        update(\.shuffleRoundStart, to: plan.shuffle?.roundStart)
        update(\.shuffleCarried, to: plan.shuffle?.carried.map(Self.joined))
    }

    /// Ids joined by commas; one this build can't read is left out.
    private static func ids(_ joined: String) -> [UUID] {
        joined.split(separator: ",").compactMap { UUID(uuidString: String($0)) }
    }

    /// Ids joined by commas, as `ids(_:)` reads them.
    private static func joined(_ ids: [UUID]) -> String {
        ids.map(\.uuidString).joined(separator: ",")
    }
}
