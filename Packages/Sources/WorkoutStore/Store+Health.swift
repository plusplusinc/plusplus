import Foundation
import OSLog
import SwiftData

/// What Apple Health is owed, read from the stored workouts alone: no list is kept beside them.
extension Store {
    /// Every finished workout session Health has no id for and can have as it is
    /// (`WorkoutSession.healthWithheld`), the earliest finish first, a tie by id. Each withheld
    /// one stays stored without an id, so every catch-up looks at it again. The sets come in the
    /// same fetch: a workout with no stored type takes its type from them.
    public func owedToHealth() throws -> [WorkoutSession] {
        var unsent = FetchDescriptor<StoredWorkoutSession>(
            predicate: #Predicate { $0.endedAt != nil && $0.healthWorkoutID == nil },
            sortBy: [SortDescriptor(\.endedAt), SortDescriptor(\.id)],
        )
        unsent.relationshipKeyPathsForPrefetching = [\.sets]
        let read = try modelContext.fetch(unsent).map(\.workoutSession)
        let owed = read.filter { $0.healthWithheld == nil }
        if owed.count < read.count {
            Logger.storage.notice("\(read.count - owed.count) workouts withheld from Apple Health")
        }
        return owed
    }

    /// Forgets the Health workout kept for the workout session `id`, so the next catch-up saves it
    /// again in place of the one Health holds; nothing if it is gone.
    public func oweHealth(_ id: WorkoutSession.ID) throws {
        guard let stored = try storedWorkoutSession(id: id) else { return }
        try saveOrRollback { stored.update(\.healthWorkoutID, to: nil) }
    }

    /// Which of the workout sessions `ids` the store still holds: a delete of one of these never
    /// landed.
    public func heldWorkoutSessions(among ids: [WorkoutSession.ID]) throws
        -> Set<WorkoutSession.ID>
    {
        let held =
            FetchDescriptor<StoredWorkoutSession>(predicate: #Predicate { ids.contains($0.id) })
        return try Set(modelContext.fetch(held).map(\.id))
    }

    /// Keeps `healthID` as the Health workout saved for `saved`; nothing if it is gone, or
    /// stored changed since it was read, as by the Watch's late actions while Health saved it,
    /// which leaves it owed for the next catch-up. The one write of an id: a save of a workout
    /// session only clears it, when asked to (`save(_:owesHealth:)`), as `oweHealth(_:)` does.
    public func markInHealth(_ saved: WorkoutSession, as healthID: UUID) throws {
        guard let stored = try storedWorkoutSession(id: saved.id),
              stored.workoutSession == saved
        else { return }
        try saveOrRollback { stored.update(\.healthWorkoutID, to: healthID) }
    }
}
