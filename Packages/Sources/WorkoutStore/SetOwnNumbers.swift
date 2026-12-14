import Foundation

/// The numbers the set whose turn it is will be logged at, where they differ from its row's
/// plan: stepped on its own sheet before its log. Only for that set, and dropped at its log.
public struct SetOwnNumbers: Equatable, Sendable {
    public var set: PlannedSet
    public var numbers: SetNumbers

    public init(set: PlannedSet, numbers: SetNumbers) {
        self.set = set
        self.numbers = numbers
    }
}

extension LiveWorkout {
    /// The numbers of `set`: as done once logged; else its own numbers where they are held for
    /// it and fit its row; else its row's plan. The one answer the log's default, the current
    /// exercise's figures, the Watch's page, and the Lock Screen all read. Nil for a set whose
    /// row is gone.
    public func numbers(of set: PlannedSet) -> SetNumbers? {
        if let logged = workoutSession.sets.first(where: { $0.planned == set }) {
            return logged.numbers
        }
        guard let row = workout.exercises.first(where: { $0.id == set.row }) else { return nil }
        let plan = row.plannedNumbers
        if let own = workoutSession.ownNumbers, own.set == set, own.numbers.fits(plan) {
            return own.numbers
        }
        return plan
    }

    /// The workout session with `set` changed to `numbers`: a logged set's numbers as done
    /// (`WorkoutSession.changing(_:to:)`); the set whose turn it is, not yet logged, the numbers
    /// it will be logged at, where they fit its row, held only while they differ from its plan;
    /// a timed set's time stays its plan's, which its count gives. Any other set: unchanged.
    func changing(_ set: PlannedSet, to numbers: SetNumbers) -> WorkoutSession {
        if workoutSession.sets.contains(where: { $0.planned == set }) {
            return workoutSession.changing(set, to: numbers)
        }
        guard workoutSession.isInProgress, set == currentSet,
              let row = workout.exercises.first(where: { $0.id == set.row })
        else { return workoutSession }
        let plan = row.plannedNumbers
        guard numbers.fits(plan) else { return workoutSession }
        var own = numbers
        if plan.target.isTime {
            own.target = plan.target
        }
        var changed = workoutSession
        changed.ownNumbers = own == plan ? nil : SetOwnNumbers(set: set, numbers: own)
        return changed
    }

    /// The workout session as `edited` replaces the workout, its own numbers dropped where
    /// their set is gone, is no longer the one whose turn it is, or they no longer fit its row:
    /// a row removed, its round past the new count, a row moved ahead of it, reps turned to a
    /// time, a weight gone or added.
    func droppingOwnNumbers(for edited: Workout) -> WorkoutSession {
        guard let own = workoutSession.ownNumbers else { return workoutSession }
        let row = edited.exercises.first { $0.id == own.set.row }
        let stillCurrent = LiveWorkout(workout: edited, workoutSession: workoutSession)
            .currentSet == own.set
        if let row, stillCurrent, own.set.round <= row.plan.sets,
           own.numbers.fits(row.plannedNumbers)
        {
            return workoutSession
        }
        var dropped = workoutSession
        dropped.ownNumbers = nil
        return dropped
    }
}

extension WorkoutExercise {
    /// The row with its plan's reps or time, and its weight where it holds one, set to
    /// `numbers`: a set's own numbers read as the row's plan reads.
    public func at(_ numbers: SetNumbers?) -> Self {
        guard let numbers else { return self }
        var row = self
        row.plan.target = numbers.target
        if let weight = numbers.weight, row.plan.weight != nil {
            row.plan.weight = weight
        }
        return row
    }
}
