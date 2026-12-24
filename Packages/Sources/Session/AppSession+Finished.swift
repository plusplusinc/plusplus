import Foundation
import WorkoutStore

/// The screen after a workout (`Screen.finished`): what was done against the plan, which
/// exercises' plans take it, a set put right, and the Watch's heart rate, from Finish until Done.
extension AppSession {
    /// Shows the workout just finished, once `lead` has passed: a finish's "++" and the rest
    /// after it, through which the screen holds still (`isHeldStill`), as a trip through the
    /// drawer's does. Whatever ends a trip lands this too, so an app left meanwhile comes back to
    /// it. With no workout just finished it does nothing.
    public func showFinished(after lead: Duration = .zero) {
        guard trip == nil, finished != nil, justFinished != nil else { return }
        guard lead > .zero else {
            land(on: .finished)
            return
        }
        trip = DrawerTrip(place: .finished, step: .lead)
        let clock = beatClock
        trip?.beats = Task { [weak self] in
            guard await (try? clock.sleep(for: lead, tolerance: .zero)) != nil,
                  !Task.isCancelled
            else { return }
            self?.closeDrawer()
        }
    }

    /// Has the plan of `row` take what was done, or keep what it was: saved at once, and a choice
    /// taken back puts the plan back.
    public func adopt(_ row: WorkoutExercise.ID, _ takesDone: Bool) {
        finished?.adopt(row, takesDone)
        saveNext()
    }

    /// Puts right a set of the workout just finished: stored, and in Log. A plan that took what
    /// was done follows it. Apple Health holds no sets, so nothing of it changes.
    public func correct(_ set: PlannedSet, to numbers: SetNumbers) {
        guard let before = finished?.workoutSession else { return }
        let corrected = before.correcting(set, to: numbers)
        guard corrected != before else { return }
        finished?.workoutSession = corrected
        showInLog(corrected, over: before)
        // A read of the log under way, begun before this write, reads again after it.
        finishes += 1
        workoutSessionWrites.yield(.write(.save(corrected)))
        saveNext()
    }

    /// Takes the Watch's heart rate through workout session `id`; dropped for any but the one just
    /// finished. Kept in memory alone: it draws this screen, and nothing stores it.
    public func take(_ readings: [HeartRate], of id: WorkoutSession.ID) {
        guard finished?.workoutSession.id == id else { return }
        finished?.take(readings)
    }

    /// The open workout with the plans chosen, if it is still the one finished.
    private func saveNext() {
        guard let finished, workoutSession == nil, current.id == finished.workout.id,
              finished.next != current
        else { return }
        save(finished.next)
    }
}
