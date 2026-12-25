#if DEBUG
import WorkoutStore

extension WatchWorkout {
    /// Runs `workout` on the wrist alone, from Start, with no phone.
    public func runAlone(_ workout: Workout) {
        isAlone = true
        ended = nil
        linked = LinkedWorkout(alone: workout, startedAt: now())
        changed()
    }
}
#endif
