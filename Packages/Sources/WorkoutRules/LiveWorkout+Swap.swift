import Foundation

/// A workout under way whose row was given another exercise (`Workout.swap(_:for:in:)`).
extension LiveWorkout {
    /// `set` as logged, where it, or with no side a side of it, was done as an exercise its row
    /// no longer is; nil for one done as the row's own, not logged, or of a row gone.
    public func doneAsAnother(_ set: PlannedSet) -> LoggedSet? {
        guard let row = row(of: set) else { return nil }
        return workoutSession.loggedSets(doing: set).first { $0.exerciseID != row.exercise.id }
    }

    /// `set`, one its sheet steps (`setsToStep(in:)`), done as another exercise than its row's
    /// now, to put right by the exercise it was done as, as Log does (`ReviewedSet.editable`):
    /// that one's weight, or none. Nil for one not done as another, or where nothing can be put
    /// right, as with that exercise deleted.
    public func editableAsDone(_ set: PlannedSet, in list: ExerciseList) -> EditableSet? {
        guard let done = doneAsAnother(set) else { return nil }
        return workoutSession.loggedExercises(in: list)
            .first { $0.id == done.exerciseID }?
            .sets().lazy.flatMap(\.editable).first { $0.id == set }
    }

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
