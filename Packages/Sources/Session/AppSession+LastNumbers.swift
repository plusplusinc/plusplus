import Foundation
import OSLog
import WorkoutStore

/// The numbers each exercise was last set at: as the store had them at launch, and as set since.
struct LastNumbersKept {
    var stored: [Exercise.ID: LastNumbers] = [:]
    /// Every one set since launch, which goes with each save of a workout: only the newest save
    /// waiting lands, so one alone could be dropped with the save it was made in.
    var sinceLaunch: [Exercise.ID: LastNumbers] = [:]

    subscript(id: Exercise.ID) -> LastNumbers? {
        sinceLaunch[id] ?? stored[id]
    }

    mutating func forget(_ id: Exercise.ID) {
        sinceLaunch[id] = nil
        stored[id] = nil
    }
}

extension AppSession {
    /// The numbers to go with a save: every exercise's set since launch, but for one being
    /// deleted, whose save could land after the delete and bring its numbers back.
    var numbersSet: [Exercise.ID: LastNumbers] {
        lastNumbers.sinceLaunch.filter { !isDeleting($0.key) }
    }

    /// A new row of `exercise`, as every add makes one: at the numbers last set for it in any
    /// workout, or last logged for it, whichever is later; at its defaults if it was never used
    /// (`Exercise.startingPlan(in:lastSet:lastLogged:on:)`). A log not read yet, in the moment
    /// after launch, counts for nothing.
    public func newRow(of exercise: Exercise, weightUnit: WeightUnit) -> WorkoutExercise {
        let logged = workoutSession?.lastLogged(exercise.id)
            ?? log?.workoutSessions.lazy.compactMap { $0.lastLogged(exercise.id) }.first
        let row = logged.flatMap { logged in
            saved.withOpen(current).lazy.flatMap(\.exercises)
                .first { $0.id == logged.row && $0.exercise.id == exercise.id }
        }
        return WorkoutExercise(
            exercise: exercise,
            plan: exercise.startingPlan(
                in: weightUnit,
                lastSet: lastNumbers[exercise.id],
                lastLogged: logged,
                on: row,
            ),
        )
    }

    /// Keeps the numbers an edit of the open workout to `edited` set, for the next add. None of
    /// an exercise being deleted, whose numbers go with it.
    func keepNumbersSet(in edited: Workout, at now: Date) {
        for row in current.rowsSet(in: edited) where !isDeleting(row.exercise.id) {
            let id = row.exercise.id
            lastNumbers.sinceLaunch[id] = LastNumbers(
                row.plan,
                setAt: now,
                keeping: lastNumbers[id],
            )
        }
    }

    /// Reads the numbers each exercise was last set at. A read that fails leaves those set since
    /// launch, and the log.
    public func readLastNumbers() async {
        guard let store else { return }
        do {
            lastNumbers.stored = try await store.lastNumbers()
        } catch {
            Logger.session.error("The numbers last set didn't load: \(error)")
        }
    }
}
