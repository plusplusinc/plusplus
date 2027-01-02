import Foundation

/// A workout under way whose row was given another exercise (`Workout.swap(_:for:in:)`).
extension LiveWorkout {
    /// Whether `row` can be given another exercise: while it has a set left for that to be done,
    /// but not with one side of a set done, which the other side finishes as the same exercise;
    /// and, of an exercise shown in parts, from the ones with its sheet (`planned(by:)`), by the
    /// whole of it.
    public func offersSwap(of row: WorkoutExercise.ID) -> Bool {
        if let origin {
            return parts.planned(by: row).map(origin.live.offersSwap) ?? false
        }
        return !finishedRows.contains(row) && progress(of: row).halfSets.isEmpty
    }

    /// The workout session with the rest running at `now` as long as it was, where `edited` gives
    /// a row another exercise and with it another automatic rest: the person is resting from the
    /// set they did. One that rests none ends it, as a rest set to none does.
    func holdingRest(for edited: Workout, at now: Date) -> WorkoutSession {
        guard !workout.rowsSwapped(in: edited).isEmpty,
              case let .resting(rest) = situation(at: now)
        else { return workoutSession }
        let gap = LiveWorkout(workout: edited, workoutSession: workoutSession).restGap
        guard gap > 0 else { return workoutSession }
        var held = workoutSession
        held.sets[held.sets.count - 1].restAdjustment = rest.length - gap
        return held
    }
}
