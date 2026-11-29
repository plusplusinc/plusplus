import Foundation
import OSLog
import SwiftData

extension Store {
    /// The week planned on Week, its order holding only saved workouts; an empty plan if none
    /// was ever saved.
    public func weekPlan() throws -> WeekPlan {
        guard let stored = try storedWeekPlan() else { return WeekPlan() }
        let saved = try Set(modelContext.fetch(FetchDescriptor<StoredWorkout>()).map(\.id))
        return stored.weekPlan.keeping(saved)
    }

    /// Saves the week plan, edited at `now`, its order holding only saved workouts: a change
    /// saved after a delete never puts the deleted workout back.
    public func save(_ weekPlan: WeekPlan, at now: Date = .now) throws {
        let saved = try Set(modelContext.fetch(FetchDescriptor<StoredWorkout>()).map(\.id))
        let target = try storedWeekPlan() ?? {
            let new = StoredWeekPlan(id: UUID())
            modelContext.insert(new)
            return new
        }()
        target.write(weekPlan.keeping(saved))
        target.editedAt = now
        try modelContext.save()
    }

    /// Every finished workout as the week plan reads it: its workout and its end.
    func finishes() throws -> [WorkoutFinish] {
        try modelContext.fetch(FetchDescriptor<StoredWorkoutSession>(
            predicate: #Predicate { $0.endedAt != nil },
        )).compactMap { stored in
            guard let workoutID = stored.workoutID, let endedAt = stored.endedAt else { return nil }
            return WorkoutFinish(workoutID: workoutID, endedAt: endedAt)
        }
    }

    /// Takes a workout deleted out of the stored order, unsaved: the delete's own save takes it.
    func dropFromWeekPlan(_ id: Workout.ID) throws {
        guard let stored = try storedWeekPlan() else { return }
        var plan = stored.weekPlan
        plan.remove(id)
        stored.write(plan)
    }

    /// The workout up now that launch opens, marked opened at `now`: the week plan's, while
    /// no other workout has been opened or edited since the start of the day it became up.
    /// Nil otherwise, for launch's own rule. A mark that doesn't save is logged, not thrown:
    /// the workout up still opens.
    func workoutUp(
        among workouts: [StoredWorkout],
        now: Date,
        calendar: Calendar,
    ) throws -> StoredWorkout? {
        guard let stored = try storedWeekPlan() else { return nil }
        let plan = stored.weekPlan.keeping(Set(workouts.map(\.id)))
        guard let upNext = try plan.upNext(finishes: finishes(), now: now, calendar: calendar),
              upNext.isUp, let upFrom = upNext.upFrom,
              let up = workouts.first(where: { $0.id == upNext.workoutID }),
              !workouts.contains(where: { $0.id != up.id && $0.recency >= upFrom })
        else { return nil }
        up.openedAt = now
        do {
            try modelContext.save()
        } catch {
            modelContext.rollback()
            Logger.storage.error("The workout up didn't save as opened: \(error)")
        }
        return up
    }

    private func storedWeekPlan() throws -> StoredWeekPlan? {
        var latest = FetchDescriptor<StoredWeekPlan>(
            sortBy: [SortDescriptor(\.editedAt, order: .reverse), SortDescriptor(\.id)],
        )
        latest.fetchLimit = 1
        return try modelContext.fetch(latest).first
    }
}
