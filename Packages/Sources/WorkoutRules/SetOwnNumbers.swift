import Foundation

/// The numbers the set whose turn it is will be logged at, where a person changed them from those
/// it follows (`LiveWorkout.numbersFollowed(by:of:)`), its row's plan for most: stepped on its own
/// sheet, or by the Watch's crown, before its log. Each value apart: a set stepped to 7 reps
/// holds its reps alone, and its weight follows the plan's, as a weight stepped leaves the reps
/// following it. Only for that set, and dropped at its log.
public struct SetOwnNumbers: Equatable, Sendable {
    public var set: PlannedSet
    /// Its own reps or distance; nil where it follows. Never a time: a timed set's
    /// count gives it.
    public var target: SetTarget?
    /// Its own weight; nil where it follows.
    public var weight: Weight?

    public init(set: PlannedSet, target: SetTarget? = nil, weight: Weight? = nil) {
        self.set = set
        self.target = target
        self.weight = weight
    }

    /// The values of `numbers` that differ from `plan`, each where it fits it: reps over reps, a
    /// distance over a distance, a weight where the plan has one. Nil where none do.
    init?(set: PlannedSet, numbers: SetNumbers, over plan: SetNumbers) {
        self.init(set: set)
        if Self.fits(numbers.target, plan.target), !numbers.target.isSame(as: plan.target) {
            target = numbers.target
        }
        if plan.weight != nil, !numbers.hasSameWeight(as: plan) {
            weight = numbers.weight
        }
        guard !isEmpty else { return nil }
    }

    /// Whether a set planned at `planned` can hold `target` as its own: the same measure, and not
    /// a time.
    private static func fits(_ target: SetTarget, _ planned: SetTarget) -> Bool {
        target.measure == planned.measure && !planned.isTime
    }

    package var isEmpty: Bool {
        target == nil && weight == nil
    }

    /// The set's numbers: `plan`'s, with each of its own values that still fits it in place.
    func numbers(over plan: SetNumbers) -> SetNumbers {
        fitting(plan).map {
            SetNumbers(target: $0.target ?? plan.target, weight: $0.weight ?? plan.weight)
        } ?? plan
    }

    /// These with each value that no longer fits `plan` dropped: reps where it now plans a
    /// time, a weight where it now has none. Nil where none is left.
    func fitting(_ plan: SetNumbers) -> Self? {
        var kept = self
        if let target, !Self.fits(target, plan.target) {
            kept.target = nil
        }
        if plan.weight == nil {
            kept.weight = nil
        }
        return kept.isEmpty ? nil : kept
    }
}

extension LiveWorkout {
    /// The numbers of `set`: as done once logged, every value as it was logged; else its row's
    /// plan, a right side's weight as its left's was done (`numbersFollowed(by:of:)`), with the
    /// values held as its own in place. A set done a side at a time before Per side was turned
    /// off reads as its round in Log does, its lesser side.
    /// The one answer the log's default, the current exercise's figures, the Watch's page, and
    /// the Lock Screen all read, its weight in the row's unit (`Exercise.weightUnit`), or as
    /// logged with the row gone. Nil for a set not logged whose row is gone.
    public func numbers(of set: PlannedSet) -> SetNumbers? {
        let done = workoutSession.loggedSets(doing: set)
        let row = workout.exercises.first { $0.id == set.row }
        if !done.isEmpty {
            return LoggedRound(round: set.round, sides: done).counted.numbers
                .shown(as: row?.exercise)
        }
        guard let row else { return nil }
        let followed = numbersFollowed(by: set, of: row)
        guard let own = workoutSession.ownNumbers, own.set == set else { return followed }
        return own.numbers(over: followed).shown(as: row.exercise)
    }

    /// The numbers `set`, a set of `row` not yet logged, takes where it holds none of its own: its
    /// row's plan, but a set's second side the weight its first was done at, as last corrected,
    /// where that isn't the weight it was planned at: both are done with the same one in hand. Its
    /// reps start at the plan's. A weight planned since the first side's log is the plan's, for
    /// both. Worked out at each read, never held, so a correction of the first side reaches it.
    func numbersFollowed(by set: PlannedSet, of row: WorkoutExercise) -> SetNumbers {
        let plan = row.plannedNumbers(round: set.round)
        guard let first = workoutSession.sets.first(where: { $0.planned.lastSide == set }),
              !first.numbers.hasSameWeight(as: first.plannedNumbers),
              first.plannedNumbers.hasSameWeight(as: plan)
        else { return plan }
        return plan.taking(.weight, from: first.numbers).shown(as: row.exercise)
    }

    /// The workout session with `set` changed to `numbers`: a logged set's numbers as done
    /// (`WorkoutSession.changing(_:to:)`); the set whose turn it is, not yet logged, holds as its
    /// own each value that differs from the one it follows (`numbersFollowed(by:of:)`), so the
    /// others go on following; a value of its own that `numbers` leaves as it was stays its own,
    /// even where what it follows has come to equal it. A timed set's time stays its plan's, which
    /// its count gives. Any other set: unchanged.
    func changing(_ set: PlannedSet, to numbers: SetNumbers) -> WorkoutSession {
        if workoutSession.sets.contains(where: { $0.planned == set }) {
            return workoutSession.changing(set, to: numbers)
        }
        guard workoutSession.isInProgress, set == currentSet,
              let row = workout.exercises.first(where: { $0.id == set.row })
        else { return workoutSession }
        let followed = numbersFollowed(by: set, of: row)
        guard numbers.fits(followed) else { return workoutSession }
        var own = SetOwnNumbers(set: set, numbers: numbers, over: followed)
        if let held = workoutSession.ownNumbers, held.set == set {
            let now = held.numbers(over: followed)
            var kept = own ?? SetOwnNumbers(set: set)
            if numbers.target.isSame(as: now.target) {
                kept.target = held.target
            }
            if numbers.hasSameWeight(as: now) {
                kept.weight = held.weight
            }
            own = kept.isEmpty ? nil : kept
        }
        var changed = workoutSession
        changed.ownNumbers = own
        return changed
    }

    /// The workout session as `edited` replaces the workout, its own numbers dropped where
    /// their set is gone or is no longer the one whose turn it is (a row removed, its round past
    /// the new count, a row moved ahead of it), or is another exercise's, its row swapped, and
    /// each value dropped that no longer fits its row: reps turned to a time, a weight gone.
    func droppingOwnNumbers(for edited: Workout) -> WorkoutSession {
        guard let own = workoutSession.ownNumbers else { return workoutSession }
        let row = edited.exercises.first { $0.id == own.set.row }
        let stillCurrent = LiveWorkout(workout: edited, workoutSession: workoutSession)
            .currentSet == own.set
        let isSwapped = workout.rowsSwapped(in: edited).contains(own.set.row)
        var dropped = workoutSession
        dropped.ownNumbers = if let row, stillCurrent, !isSwapped,
                                own.set.round <= row.plan.sets
        {
            own.fitting(row.plannedNumbers(round: own.set.round))
        } else {
            nil
        }
        return dropped
    }
}
