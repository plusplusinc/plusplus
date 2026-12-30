import Foundation
import OSLog
import SwiftData

extension Store {
    /// The days and workouts planned on Routine, its order holding only saved workouts; an empty
    /// plan if none was ever saved. Either way it has Shuffle's seed (`Subroutine.seed`): a stored
    /// plan without one, from before seeds were stored, is given one here and saved with it, so
    /// Shuffle's schedule holds from this read on; an empty one is given one to save with its
    /// first change. A seed that doesn't save is logged, and given again at the next read.
    public func routine() throws -> Subroutine {
        guard let stored = try storedWeekPlan() else {
            return Subroutine(seed: .random(in: .min ... .max))
        }
        var plan = stored.subroutine
        if stored.shuffleSeed == nil {
            plan.giveSeed(.random(in: .min ... .max))
            do {
                try saveOrRollback { stored.write(plan) }
            } catch {
                Logger.storage.error("The routine's seed didn't save: \(error)")
            }
        }
        let saved = try Set(modelContext.fetch(FetchDescriptor<StoredWorkout>()).map(\.id))
        return plan.keeping(saved)
    }

    /// Saves the routine, edited at `now`, its order holding only saved workouts and `open`,
    /// the workouts open as it changed, which may not be saved yet, so a workout made on Routine
    /// keeps its place once its own first save lands, before or after this one. `routine()`
    /// reads back only saved workouts, so one never saved, or deleted, shows nowhere.
    public func save(
        _ routine: Subroutine,
        at now: Date = .now,
        keeping open: Set<Workout.ID> = [],
    ) throws {
        let saved = try Set(modelContext.fetch(FetchDescriptor<StoredWorkout>()).map(\.id))
            .union(open)
        let stored = try storedWeekPlan()
        try saveOrRollback {
            let target = stored ?? {
                let new = StoredWeekPlan(id: routine.id)
                modelContext.insert(new)
                return new
            }()
            target.id = routine.id
            target.write(routine.keeping(saved))
            target.editedAt = now
        }
    }

    /// Every finished workout as the routine reads it: its workout, its start, and its end, in
    /// the log's order (`finishedWorkoutSessions()`), reading nothing else. All that what is up
    /// and its line need, so launch reads these before its first frame and the whole log after.
    public func finishes() throws -> [WorkoutFinish] {
        var finished = FetchDescriptor<StoredWorkoutSession>(
            predicate: #Predicate { $0.endedAt != nil },
            sortBy: [SortDescriptor(\.endedAt, order: .reverse), SortDescriptor(\.id)],
        )
        finished.propertiesToFetch = [\.workoutID, \.startedAt, \.endedAt]
        return try modelContext.fetch(finished).compactMap { stored in
            guard let workoutID = stored.workoutID, let endedAt = stored.endedAt else { return nil }
            return WorkoutFinish(
                workoutID: workoutID,
                startedAt: stored.startedAt,
                endedAt: endedAt,
            )
        }
    }

    /// Takes a workout deleted out of the stored order, unsaved: the delete's own save takes it.
    func dropFromRoutine(_ id: Workout.ID) throws {
        guard let stored = try storedWeekPlan() else { return }
        var plan = stored.subroutine
        plan.remove(id)
        stored.write(plan)
    }

    /// The workout the routine has next, up today or not, until it is done, whatever was
    /// opened or edited since; launch opens it. Marked opened at `now`, so the Workouts list puts
    /// it first and, should the plan stop having it next, launch's own rule finds it. Nil with
    /// no days chosen or no workout in the order. A
    /// mark that doesn't save is logged, not thrown: the workout up still opens.
    func workoutUp(
        among workouts: [StoredWorkout],
        now: Date,
        calendar: Calendar,
    ) throws -> StoredWorkout? {
        guard let stored = try storedWeekPlan() else { return nil }
        let finishes = try finishes()
        let plan = stored.subroutine.keeping(Set(workouts.map(\.id)))
        guard let upNext = plan.upNext(finishes: finishes, now: now, calendar: calendar),
              upNext.upFrom != nil,
              let up = workouts.first(where: { $0.id == upNext.workoutID })
        else { return nil }
        do {
            try saveOrRollback { up.openedAt = now }
        } catch {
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
