import Foundation
import OSLog
import SwiftData

extension Store {
    /// The subroutines planned on Routine, their orders holding only saved workouts; one empty
    /// if none was ever saved. Each has Shuffle's seed (`Subroutine.seed`): a stored one
    /// without it, from before seeds were stored, is given one here and saved with it, so
    /// Shuffle's schedule holds from this read on; an empty one is given one to save with its
    /// first change. A seed that doesn't save is logged, and given again at the next read.
    public func routine() throws -> Routine {
        let stored = try storedSubroutines()
        var routine = Routine(stored.map(\.subroutine))
        routine.editEach { $0.giveSeed(.random(in: .min ... .max)) }
        if stored.contains(where: { $0.shuffleSeed == nil }) {
            do {
                try saveOrRollback {
                    for (row, subroutine) in zip(stored, routine.subroutines) {
                        row.write(subroutine)
                    }
                }
            } catch {
                Logger.storage.error("The routine's seed didn't save: \(error)")
            }
        }
        let saved = try Set(modelContext.fetch(FetchDescriptor<StoredWorkout>()).map(\.id))
        return routine.keeping(saved)
    }

    /// Saves the routine, edited at `now`, its orders holding only saved workouts and `open`,
    /// the workouts open as it changed, which may not be saved yet, so a workout made on Routine
    /// keeps its place once its own first save lands, before or after this one. `routine()`
    /// reads back only saved workouts, so one never saved, or deleted, shows nowhere.
    ///
    /// Diffs the stored subroutines by id: one no longer in the routine is deleted, a new one
    /// inserted, and one that didn't change left as it is.
    public func save(
        _ routine: Routine,
        at now: Date = .now,
        keeping open: Set<Workout.ID> = [],
    ) throws {
        let saved = try Set(modelContext.fetch(FetchDescriptor<StoredWorkout>()).map(\.id))
            .union(open)
        let stored = try storedSubroutines()
        try saveOrRollback {
            for row in stored where routine[row.id] == nil {
                modelContext.delete(row)
            }
            for (position, subroutine) in routine.keeping(saved).subroutines.enumerated() {
                let target = stored.first { $0.id == subroutine.id } ?? {
                    let new = StoredWeekPlan(id: subroutine.id)
                    modelContext.insert(new)
                    return new
                }()
                target.write(subroutine)
                target.update(\.position, to: position)
                if target.hasChanges {
                    target.editedAt = now
                }
            }
        }
    }

    /// Every finished workout as the routine reads it: its workout, its start, its end, and the
    /// subroutine it counts for, in the log's order (`finishedWorkoutSessions()`), reading
    /// nothing else. All that what is up and its line need, so launch reads these before its
    /// first frame and the whole log after.
    public func finishes() throws -> [WorkoutFinish] {
        var finished = FetchDescriptor<StoredWorkoutSession>(
            predicate: #Predicate { $0.endedAt != nil },
            sortBy: [SortDescriptor(\.endedAt, order: .reverse), SortDescriptor(\.id)],
        )
        finished.propertiesToFetch = [\.workoutID, \.startedAt, \.endedAt, \.subroutineID]
        return try modelContext.fetch(finished).compactMap { stored in
            guard let workoutID = stored.workoutID, let endedAt = stored.endedAt else { return nil }
            return WorkoutFinish(
                workoutID: workoutID,
                startedAt: stored.startedAt,
                endedAt: endedAt,
                subroutineID: stored.subroutineID,
            )
        }
    }

    /// Takes a workout deleted out of every stored order, unsaved: the delete's own save takes it.
    func dropFromRoutine(_ id: Workout.ID) throws {
        for stored in try storedSubroutines() {
            var subroutine = stored.subroutine
            subroutine.remove(id)
            stored.write(subroutine)
        }
    }

    /// The workout the routine has next, up today or not, until it is done, whatever was
    /// opened or edited since; launch opens it. Marked opened at `now`, so the Workouts list puts
    /// it first and, should the routine stop having it next, launch's own rule finds it. Nil with
    /// nothing scheduled (`Routine.next(finishes:now:calendar:)`). A mark that doesn't save is
    /// logged, not thrown: the workout up still opens.
    func workoutUp(
        among workouts: [StoredWorkout],
        now: Date,
        calendar: Calendar,
    ) throws -> StoredWorkout? {
        let routine = try Routine(storedSubroutines().map(\.subroutine))
            .keeping(Set(workouts.map(\.id)))
        guard routine.isSet,
              let next = try routine.next(finishes: finishes(), now: now, calendar: calendar),
              let up = workouts.first(where: { $0.id == next.workoutID })
        else { return nil }
        do {
            try saveOrRollback { up.openedAt = now }
        } catch {
            Logger.storage.error("The workout up didn't save as opened: \(error)")
        }
        return up
    }

    /// Every stored subroutine, by its place.
    private func storedSubroutines() throws -> [StoredWeekPlan] {
        try modelContext.fetch(FetchDescriptor<StoredWeekPlan>(sortBy: [
            SortDescriptor(\.position),
            SortDescriptor(\.editedAt, order: .reverse),
            SortDescriptor(\.id),
        ]))
    }
}
