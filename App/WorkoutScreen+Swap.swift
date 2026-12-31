import Session
import SwiftUI
import WorkoutStore

/// Giving a row another exercise, from its sheet (`SwapScreen`).
extension WorkoutScreen {
    /// Makes what the swap list of the row `id` offers, as it opens; nil where the row can't be
    /// swapped, its sets all logged in the workout under way.
    func exerciseSwap(of id: WorkoutExercise.ID) -> (() -> ExerciseSwap)? {
        guard let item = row(id)?.wrappedValue, canSwap(id) else { return nil }
        return {
            ExerciseSwap(
                of: item.exercise,
                in: offeredExercises,
                onPick: { swap(id, for: $0) },
                onCreate: { await swap(id, for: session.create($0)) },
            )
        }
    }

    /// Puts `exercise` in the row's place (`Workout.swap(_:for:in:)`) and tells VoiceOver what
    /// became what. Nothing for a row whose last set was logged on the Watch while the list was
    /// up, or for an exercise whose delete is confirmed.
    private func swap(_ id: WorkoutExercise.ID, for exercise: Exercise) {
        guard let old = row(id)?.wrappedValue.exercise, canSwap(id),
              old.id != exercise.id, !session.isDeleting(exercise.id)
        else { return }
        workout.swap(
            id,
            for: session.newRow(of: exercise, weightUnit: weightUnit),
            in: session.exercises.equipment,
        )
        AccessibilityNotification.Announcement(swapAnnouncement(from: old.name, to: exercise.name))
            .post()
    }

    private func canSwap(_ id: WorkoutExercise.ID) -> Bool {
        live?.offersSwap(of: id) ?? true
    }
}
