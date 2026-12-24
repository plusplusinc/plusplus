import OSLog
import WorkoutStore

extension AppSession {
    /// Deletes a saved workout, its workout sessions staying stored. For the open one, its last
    /// edit lands and the session takes a new, empty workout and shows Workouts, whether the
    /// deleted one was pushed or at the root, or Week, where one pushed from there goes back and
    /// one deleted from Week's Add workout stays, before the store deletes it, so no save can bring
    /// it back. Refused for a workout in
    /// progress, and while a switch is under way. A
    /// delete that fails leaves the workout listed.
    public func delete(_ id: Workout.ID) async {
        guard !isSwitching, workoutSession?.workoutID != id else { return }
        isSwitching = true
        defer { isSwitching = false }
        if id == current.id {
            await finishSaving()
            show(Workout(), on: [.week, .weekWorkout].contains(screen) ? .week : .workouts)
        }
        do {
            try await store?.deleteWorkout(id)
        } catch {
            Logger.session.error("The workout didn't delete: \(error)")
            return
        }
        // A read of the list the delete overtook still holds the workout: dropped.
        switches += 1
        saved.removeAll { $0.id == id }
        dropFromWeek(id)
    }

    /// A workout cleared to nothing while in progress was kept; once it ends, it is deleted, as
    /// any cleared workout is.
    func deleteIfCleared() {
        if current.isEmpty {
            saves.yield(WorkoutSave(workout: current, lastNumbers: numbersSet, keepsEmpty: false))
        }
    }
}
