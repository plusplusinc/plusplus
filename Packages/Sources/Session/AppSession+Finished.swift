import Foundation
import WorkoutStore

/// The screen after a workout (`Screen.finished`): what was done against the plan, which
/// exercises' plans take it, a set put right, there or later from Log, and the Watch's heart rate.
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
        changeFinished { $0.adopt(row, takesDone) }
    }

    /// Has `row` ask for the numbers of `plan` next time, set by hand: saved at once.
    public func setNext(_ row: WorkoutExercise.ID, _ plan: ExercisePlan) {
        changeFinished { $0.setNext(row, plan) }
    }

    /// The finished workout session `id`: as Log holds it, or, for the one just finished with the
    /// log not read yet, as the screen after it does.
    public func finishedWorkoutSession(_ id: WorkoutSession.ID) -> WorkoutSession? {
        log?.workoutSession(id: id)
            ?? finished.map(\.workoutSession).flatMap { $0.id == id ? $0 : nil }
    }

    /// Puts right a set of the workout just finished, on the screen after it: stored, and in Log.
    /// A plan that took what was done follows it.
    public func correct(_ set: PlannedSet, to numbers: SetNumbers) {
        guard let id = finished?.workoutSession.id else { return }
        correct(set, to: numbers, in: id) { corrected in
            changeFinished { $0.workoutSession = corrected }
            return .write(.save(corrected))
        }
    }

    /// Puts right a set of the finished workout `id` from Log: stored, and in everything Log
    /// works out, and no workout's plan changes, whichever it was.
    public func correct(_ set: PlannedSet, to numbers: SetNumbers, inLog id: WorkoutSession.ID) {
        correct(set, to: numbers, in: id) { corrected in
            if finished?.workoutSession.id == id {
                finished?.workoutSession = corrected
            }
            return .fix(corrected)
        }
    }

    /// `keep` takes the corrected workout session where it shows, and gives the write that stores
    /// it. Apple Health holds no sets, so nothing of it changes.
    private func correct(
        _ set: PlannedSet,
        to numbers: SetNumbers,
        in id: WorkoutSession.ID,
        keep: (WorkoutSession) -> WorkoutSessionQueueEntry,
    ) {
        // As Log holds it, where it does: a read since the finish may have brought more of it.
        guard let before = finishedWorkoutSession(id) else { return }
        let corrected = before.correcting(set, to: numbers)
        guard corrected != before else { return }
        let write = keep(corrected)
        showInLog(corrected, over: before)
        // A read of the log under way, begun before this write, reads again after it.
        finishes += 1
        workoutSessionWrites.yield(write)
        if finished?.workoutSession.id == id {
            // The link joins the Watch's late sets to this one, not to the one before it.
            onWorkoutChange.forEach { $0(.save(corrected)) }
        }
    }

    /// Takes the Watch's heart rate through workout session `id`; dropped for any but the one just
    /// finished. Kept in memory alone: it draws the workout's page, and nothing stores it.
    public func take(_ readings: [HeartRate], of id: WorkoutSession.ID) {
        guard finished?.workoutSession.id == id else { return }
        finished?.take(readings)
        health.noteWatchHeartRate()
    }

    /// Changes the workout just finished, and saves what that changes of the plans chosen onto
    /// the open workout, if it is still the one finished. Only that, so a plan edited since the
    /// finish keeps the edit, and with `keepsEdits`, as for a set joined late rather than a tap
    /// here, a row whose numbers were edited since keeps them all.
    ///
    /// No edit by hand: the workout is as recent as its finish left it, so the next launch goes
    /// where it would have, and an added exercise starts at what was logged for it, as with no
    /// choice made.
    func changeFinished(
        keepingEdits keepsEdits: Bool = false,
        _ change: (inout FinishedWorkout) -> Void,
    ) {
        guard var changed = finished else { return }
        let before = changed.next
        change(&changed)
        finished = changed
        guard workoutSession == nil, current.id == changed.workout.id else { return }
        var workout = current
        for (old, new) in zip(before.exercises, changed.next.exercises) where old.plan != new.plan {
            guard var row = workout.exercises.first(where: { $0.id == old.id }) else { continue }
            if keepsEdits {
                // As the open workout has it: a superset's first row may have just changed this
                // one's rounds in `workout`.
                var plan = current.exercises.first { $0.id == old.id }?.plan
                plan?.rest = old.plan.rest
                guard plan == old.plan else { continue }
            }
            row.plan = row.plan.merging(new.plan, since: old.plan)
            workout.update(row)
        }
        guard workout != current else { return }
        current = workout
        queueSave(WorkoutSave(
            workout: workout,
            lastNumbers: numbersSet,
            keepsEmpty: false,
            isEdit: false,
        ))
        onWorkoutChange.forEach { $0(nil) }
    }
}
