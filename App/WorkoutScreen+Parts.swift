import Session
import SwiftUI
import WorkoutStore

/// The workout under way as the screen shows it: an exercise swapped partway in two, the one done
/// and the one to do (`WorkoutParts`). Every set and row the screen holds, and its phase with it,
/// is a shown one. What changes the workout hands it to the session, which finds the workout's own
/// (`AppSession+Parts.swift`), and an edit of the plan is made on `workout`, the saved one.
extension WorkoutScreen {
    /// The workout in progress as stored, every log in it: what the key's taps read.
    var live: LiveWorkout? {
        session.parts?.shown
    }

    /// The workout as the screen draws it: `live`, or as End took it from the store until the
    /// list leaves it (`LiveWorkoutPhase.drawnWorkoutSession`), less the sets logged and not yet
    /// shown (`LiveWorkoutPhase.hidden`). Everything drawn reads it.
    var shown: LiveWorkout? {
        (session.workoutSession ?? phase.drawnWorkoutSession).map {
            LiveWorkout(workout: workout, workoutSession: $0).parts(knowing: session.exercises)
                .drawing(heldRow).shown.hiding(phase.hidden)
        }
    }

    /// The workout whose rows the list draws: in progress, as `shown` has it.
    var listed: Workout {
        shown?.workout ?? drawnWorkout
    }

    /// Whether `id`'s place reads as a round (`LiveWorkout.goesInRounds(_:)`), as it is listed.
    func goesInRounds(_ id: WorkoutExercise.ID) -> Bool {
        // Once `shown` is nil, `listed` is the drawn workout; each read of `shown` builds it.
        shown?.goesInRounds(id) ?? drawnWorkout.goesInRounds(id)
    }

    /// The workout as shown with `workoutSession` in progress, one the phase holds, with the
    /// workout's own sets.
    func inParts(_ workoutSession: WorkoutSession) -> LiveWorkout {
        LiveWorkout(workout: workout, workoutSession: workoutSession)
            .parts(knowing: session.exercises).shown
    }

    /// The row with this id, bound by id rather than by index, so a sheet still showing it
    /// never reads past the end of the rows once it is deleted. Of an exercise swapped partway,
    /// its part's sets (`WorkoutParts.editable(_:)`); nil for the part done, which plans none.
    func row(_ id: WorkoutExercise.ID) -> Binding<WorkoutExercise>? {
        guard let current = editable(id) else { return nil }
        return Binding {
            editable(id) ?? current
        } set: { item in
            session.edit(workoutID, row: item) { settlingPhase(after: $0) }
        }
    }

    private func editable(_ id: WorkoutExercise.ID) -> WorkoutExercise? {
        session.parts.map { $0.editable(id) } ?? workout.exercises.first { $0.id == id }
    }

    /// Changes the workout by `write`, and where that shows a set or a row in another place than
    /// before, as a swap that splits an exercise does, settles the screen on it at once
    /// (`landAtOnce()`): the phase holds sets, which may name others now. False where it does not,
    /// with `write` done. The rows that come or go do so with no motion, under the sheet the swap
    /// was picked in.
    func landsOnParts(after write: () -> Void) -> Bool {
        let before = session.parts
        write()
        guard let before, let after = session.parts, !after.placesSets(as: before)
        else { return false }
        // Swapped back with no set done as the other, a row is the exercise it was before the
        // first swap, drawn so from the sheet's first frame down: there is nothing to roll to.
        if let hold = swapHold, hold.isSettling, after.joins(hold.row.id, since: before) {
            swapHold?.isShown = true
        }
        landAtOnce()
        return true
    }
}
