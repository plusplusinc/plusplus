import DesignSystem
import Session
import SwiftUI
import WorkoutStore

/// Giving a row another exercise, from its sheet (`SwapScreen`), as a few beats one after the
/// other, so the change is seen to happen:
///
/// 1. At the tap, the swap is saved, and the list's check moves to the exercise picked and rests
///    there (`swapPicked`).
/// 2. The whole sheet closes to the workout, whose row still shows the exercise it had.
/// 3. The sheet gone, a row not whole in view is scrolled to, as little as shows it, and after a
///    rest (`addPause`) its name rolls to the new one in its place (`RowLabel.subject`), and of
///    its plan, its sets, and the workout's equipment, what differs changes with it.
///
/// Only what is drawn waits (`drawnWorkout`). The key, the Watch, and every write have the new
/// exercise from the tap, and a set logged or Start pressed meanwhile shows it at once.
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
                editing: ProgressionEditing(
                    change: {
                        session.change($0)
                        return offeredExercises
                    },
                    create: session.create,
                ),
            )
        }
    }

    /// Puts `exercise` in the row's place (`Workout.swap(_:for:in:)`), the row drawn as it was
    /// until its beat. False, with nothing changed, for a row whose last set was logged on the
    /// Watch while the list was up, or for an exercise whose delete is confirmed.
    private func swap(_ id: WorkoutExercise.ID, for exercise: Exercise) -> Bool {
        // The saved row, whole: it is what a part is cut from, held or not.
        guard let old = workout.exercises.first(where: { $0.id == id }), canSwap(id),
              old.exercise.id != exercise.id, !session.isDeleting(exercise.id)
        else { return false }
        swapHold = SwapHold(row: old, newName: exercise.name)
        workout.swap(
            id,
            for: session.newRow(of: exercise, weightUnit: weightUnit),
            in: session.exercises.equipment,
        )
        swapHold?.isSettling = false
        return true
    }

    /// Begins the count a swap leaves due on the set the screen is up on, so its "Start in" counts
    /// from where the new name lands, standing full until then. During a rest, or on the way to a
    /// set, its end and its landing begin it as ever.
    func beginSwapCount() {
        guard heldRow != nil, phase.isAtRest else { return }
        session.beginCount(at: .now.addingTimeInterval(Self.swapShows / .seconds(1)))
    }

    /// From a pick to the new exercise showing, with the row in view.
    private static let swapShows = swapPicked + exerciseSheetGone + addPause

    private func canSwap(_ id: WorkoutExercise.ID) -> Bool {
        live?.offersSwap(of: id) ?? true
    }

    /// The workout as the screen draws it: a row just swapped as it was until its beat.
    var drawnWorkout: Workout {
        workout.drawing(heldRow)
    }

    /// The row swapped and not yet drawn so, as it was.
    var heldRow: WorkoutExercise? {
        swapHold.flatMap { $0.isShown ? nil : $0.row }
    }

    /// Shows the swap held once the sheet has gone, on deadlines from its tap. The screen's own
    /// task, so it ends with the screen, or as something else shows the swap first.
    func showSwap() async {
        guard let hold = swapHold else { return }
        do {
            try await beat(until: hold.tapped + Self.swapPicked + Self.exerciseSheetGone)
            if let y = scrollShowingSwap() {
                withAnimation(reduceMotion ? nil : .scroll) {
                    scrollPosition.scrollTo(y: y)
                }
                try await beat(until: .now + Self.scrollLanding)
            }
            try await beat(until: .now + Self.addPause)
        } catch { return }
        if reduceMotion {
            // The words that change crossfade in their place (`RollingLines`), and the rows are
            // where they go at once. The whole list crossfading, the ones that stay dimmed.
            swapHold = nil
        } else {
            withAnimation(.roll) { swapHold?.isShown = true }
        }
        focusedRow = hold.row.id
        // Landing on the row, VoiceOver would cut this off.
        var swapped = AttributedString(swapAnnouncement(
            from: hold.row.exercise.name,
            to: hold.newName,
        ))
        swapped.accessibilitySpeechAnnouncementPriority = .high
        AccessibilityNotification.Announcement(swapped).post()
        // The rail draws its strokes once until the row has settled at its new height.
        try? await beat(until: .now + .seconds(Motion.roll) + Self.addPause)
        guard !Task.isCancelled else { return }
        swapHold = nil
    }

    /// Where to scroll the list so the swapped row shows whole; nil where it does, or while a
    /// motion of the workout's own has the list.
    private func scrollShowingSwap() -> CGFloat? {
        guard phase.isAtRest || phase == .idle, let extent = rowFrames.extent,
              let row = rowFrames.swapped
        else { return nil }
        let y = extent.scrolledY(showing: row.minY, to: row.maxY)
        return abs(y - extent.scrolledY) < 1 ? nil : y
    }

    /// From a pick to its sheet starting down, the check seen on the exercise picked: a breath, as
    /// between any two beats of a change shown (`addPause`).
    static let swapPicked = addPause
}

/// A swap being shown: the row as it was, drawn until its beat, and when the new exercise was
/// tapped. It lasts until the row has rolled, so the rail draws its strokes once all through
/// (`Rail`'s `isMoving`): a superset's loop, drawn by its row, jumped to the row's new height as
/// the roll began.
struct SwapHold {
    let row: WorkoutExercise
    let newName: String
    let tapped = ContinuousClock.now
    /// Whether the swap is still being stored. The screen settling on the parts it makes keeps
    /// the hold then, and lets go of any other (`settleAtOnce()`): let go and held again, the
    /// new list drew the new name first, which then faded out behind the old one.
    var isSettling = true
    /// Whether the new exercise is drawn: from the start of its roll.
    var isShown = false
}
