import Foundation
import OSLog
import SwiftData

extension Store {
    /// The week planned on Week, its order holding only saved workouts; an empty plan if none
    /// was ever saved. Either way it has Shuffle's seed (`WeekPlan.seed`): a stored plan
    /// without one, from before seeds were stored, is given one here and saved with it, so
    /// Shuffle's schedule holds from this read on; an empty one is given one to save with its
    /// first change. A seed that doesn't save is logged, and given again at the next read.
    public func weekPlan() throws -> WeekPlan {
        guard let stored = try storedWeekPlan() else {
            return WeekPlan(seed: .random(in: .min ... .max))
        }
        if stored.shuffleSeed == nil {
            var seeded = stored.weekPlan
            seeded.giveSeed(.random(in: .min ... .max))
            stored.write(seeded)
            do {
                try modelContext.save()
            } catch {
                modelContext.rollback()
                Logger.storage.error("The week plan's seed didn't save: \(error)")
            }
        }
        let saved = try Set(modelContext.fetch(FetchDescriptor<StoredWorkout>()).map(\.id))
        return stored.weekPlan.keeping(saved)
    }

    /// Saves the week plan, edited at `now`, its order holding only saved workouts and `open`,
    /// the workout open as it changed, which may not be saved yet, so a workout made on Week
    /// keeps its place once its own first save lands, before or after this one. `weekPlan()`
    /// reads back only saved workouts, so one never saved, or deleted, shows nowhere.
    public func save(
        _ weekPlan: WeekPlan,
        at now: Date = .now,
        keeping open: Workout.ID? = nil,
    ) throws {
        var saved = try Set(modelContext.fetch(FetchDescriptor<StoredWorkout>()).map(\.id))
        if let open {
            saved.insert(open)
        }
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
    /// no other workout has been opened or edited after it became up: the start of its first
    /// day, or a later change on Routine or turn of Shuffle that put it first
    /// (`WeekPlan.upSince(_:)`). Nil otherwise, for launch's own rule. A mark that doesn't save
    /// is logged, not thrown: the workout up still opens.
    func workoutUp(
        among workouts: [StoredWorkout],
        now: Date,
        calendar: Calendar,
    ) throws -> StoredWorkout? {
        guard let stored = try storedWeekPlan() else { return nil }
        let finishes = try finishes()
        let plan = stored.weekPlan.keeping(Set(workouts.map(\.id)))
        guard let upNext = plan.upNext(finishes: finishes, now: now, calendar: calendar),
              upNext.isUp, let upSince = plan.upSince(upNext),
              let up = workouts.first(where: { $0.id == upNext.workoutID }),
              // After, not at: a debug build's `-today` clock stands still, so a launch's open
              // and a drag after it share one time, and the drag came later.
              !workouts.contains(where: { $0.id != up.id && $0.recency > upSince })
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
