import WorkoutStore

extension AppSession {
    /// Deletes a saved workout, its workout sessions staying stored. For the open one, its last
    /// edit lands and the session takes a new, empty workout and shows Workouts, whether the
    /// deleted one was pushed or at the root, or Routine, where one pushed from there goes back
    /// and one deleted from Routine's Add workout stays, or the workout session one was pushed onto
    /// in Log, before the store deletes it, so no save can bring it back. Refused for a workout in
    /// progress, and while a switch is under way. One the
    /// store refuses leaves the list all the same, and is made again (`StoreWrites`).
    public func delete(_ id: Workout.ID) async {
        guard !isSwitching, workoutSession?.workoutID != id else { return }
        isSwitching = true
        defer { isSwitching = false }
        if id == current.id {
            await finishSaving()
            let shown: Screen = switch screen {
            case .routine, .routineWorkout: .routine
            case let .loggedWorkout(id): .workoutSession(id)
            case .workout, .workouts, .pushedWorkout, .log, .workoutSession: .workouts
            }
            show(Workout(), on: shown)
        }
        await writes.land(.delete(.workout(id)))
        // A read of the list the delete overtook still holds the workout: dropped.
        switches += 1
        saved.removeAll { $0.id == id }
        dropFromRoutine(id)
    }
}
