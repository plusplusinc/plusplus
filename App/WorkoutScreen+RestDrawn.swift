import DesignSystem
import SwiftUI
import WorkoutStore

/// A rest as the rows draw it (`WorkoutScreen+Resting.swift`): the block between two exercises,
/// the wait in the current exercise's figures' slot, and the time each count shows.
extension WorkoutScreen {
    /// The rest between exercises as drawn: the row it is in, whether `above` the row's label, and
    /// the block, open once it shows; worked out once for all the rows. Nil with none drawn.
    func drawnRestBlock() -> DrawnRestBlock? {
        if let rest = phase.drawnRest, !rest.isWithinExercise, rest.beat >= .shown,
           let (resting, workoutSession) = drawnResting,
           let row = restRow(of: rest, in: workoutSession)
        {
            let block = RestBlock(
                stage: .open,
                length: resting.length,
                state: Self.countState(of: resting, on: workoutSession, end: phase.drawnEnd),
            )
            return DrawnRestBlock(row: row, above: rest.isBack, block: block)
        }
        // Skipped, its room closes with the move on showing the time it had at the tap: closed
        // as a rest that ran out is, on an empty rest, it read 0:00 as it went.
        if let leaving = phase.leavingRest, leaving.beat != nil, let live,
           let skippedAt = live.workoutSession.sets.last?.restSkippedAt,
           let skipped = live.rest(), skipped.after == leaving.set,
           let row = restRow(after: leaving.set, isBack: leaving.isBack, in: live.workoutSession)
        {
            // Held as a pause holds it, where the skip came in one: the time left at the tap.
            let left = skipped.remaining(atClock: skippedAt)
            let block = RestBlock(
                stage: .none,
                length: 0,
                state: live.workoutSession.isPaused ? .paused(left: left) : .held(left: left),
            )
            return DrawnRestBlock(row: row, above: leaving.isBack, block: block)
        }
        // Ended mid-rest, its room closes with the list showing the time it had.
        if let (rest, workoutSession) = phase.restLeft, !rest.isWithinExercise,
           let row = restRow(of: rest, in: workoutSession),
           let left = LiveWorkout(workout: workout, workoutSession: workoutSession)
               .rest()
        {
            let block = RestBlock(
                stage: .none,
                length: left.length,
                state: Self.countState(of: left, on: workoutSession, stopped: true),
            )
            return DrawnRestBlock(row: row, above: rest.isBack, block: block)
        }
        return nil
    }

    /// Where `rest`'s count stands: running to its end, on `workoutSession`'s clock running on
    /// from now, or still (`LiveWorkoutRest.shownLeft(atClock:)`): skipped, paused, ended, or
    /// `stopped`, the list having left the workout End took, whose going holds it, not a pause it
    /// ended in; or where it stood at `end`, End's choice (`LiveWorkoutPhase.drawnEnd`), as the
    /// list shrinks out of that workout: running on through the shrink, the count went on with a
    /// second's roll as it went.
    static func countState(
        of rest: LiveWorkoutRest,
        on workoutSession: WorkoutSession,
        stopped: Bool = false,
        end: Date? = nil,
    ) -> CountState {
        let holds = rest.skippedAt != nil || stopped || end != nil || workoutSession.isPaused
            || !workoutSession.isInProgress
        return CountState(
            ends: workoutSession.date(ofClock: rest.endClock),
            left: holds ? rest.shownLeft(atClock: workoutSession.clock(at: end ?? .now)) : nil,
            isPaused: workoutSession.isPaused && !stopped,
        )
    }

    /// The rest between two sets of the current exercise, `id`, in its figures' slot: running
    /// from the log until its end, then over as it swaps back; else unseen, keeping the slot as
    /// tall as the rest for every set of an exercise that rests between them. Nil for any other
    /// row, and an exercise with no rest between its sets but the one running: a superset's
    /// member up again in its next round, as a reorder mid-round leaves it, rests the round's
    /// rest there (`Workout.restBetweenSets(after:)`).
    func setRest(of id: WorkoutExercise.ID, current: WorkoutExercise.ID?) -> SlotCount? {
        guard id == current, shown != nil else { return nil }
        if let within = phase.drawnRest, within.isWithinExercise, within.beat >= .shown,
           let (resting, workoutSession) = drawnResting
        {
            let state = Self.countState(of: resting, on: workoutSession, end: phase.drawnEnd)
            return SlotCount(
                length: resting.length,
                state: within.beat == .returning ? .over(from: state) : state,
                turns: within.beat == .settled,
            )
        }
        let gap = workout.restBetweenSets(of: id).map(LiveWorkout.running(rest:)) ?? 0
        return gap > 0 ? SlotCount(length: gap, state: .waiting) : nil
    }
}

/// The rest between exercises as drawn, in `row`, under its label or `above` it.
struct DrawnRestBlock {
    let row: WorkoutExercise.ID
    let above: Bool
    let block: RestBlock

    /// The block in `id`'s row, under its label or `above` it: this one there, else closed.
    func block(in id: WorkoutExercise.ID, above: Bool) -> RestBlock {
        id == row && above == self.above ? block : .closed
    }
}
