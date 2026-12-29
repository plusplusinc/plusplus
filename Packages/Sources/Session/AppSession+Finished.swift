import Foundation
import WorkoutStore

/// A finished workout, just after it (`Screen.finished`) and from Log: a set put right, the way to
/// the workout it was a time through, and the Watch's heart rate.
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

    /// The finished workout session `id`: as Log holds it, or, for the one just finished with the
    /// log not read yet, as the screen after it does.
    public func finishedWorkoutSession(_ id: WorkoutSession.ID) -> WorkoutSession? {
        log?.workoutSession(id: id)
            ?? finished.map(\.workoutSession).flatMap { $0.id == id ? $0 : nil }
    }

    /// The saved workout that `workoutSession` was a time through, as it is now; nil once deleted.
    public func workout(of workoutSession: WorkoutSession) -> Workout? {
        listed.first { $0.id == workoutSession.workoutID }
    }

    /// Edit workout, on a finished workout: opens the workout it was a time through. Just finished,
    /// the screen it was done on turns back into it; from Log, it is pushed onto the workout
    /// session, where back returns.
    public func editWorkout(of workoutSession: WorkoutSession, weightUnit: WeightUnit) async {
        await open(
            workoutSession.workoutID,
            weightUnit: weightUnit,
            on: screen == .finished ? finishedOn : .loggedWorkout(workoutSession.id),
        )
    }

    /// Puts right a set of the finished workout `id`: stored, and in everything Log works out. No
    /// workout's plan changes, and Apple Health holds no sets, so nothing of it does.
    public func correct(_ set: PlannedSet, to numbers: SetNumbers, in id: WorkoutSession.ID) {
        // As Log holds it, where it does: a read since the finish may have brought more of it.
        guard let before = finishedWorkoutSession(id) else { return }
        let corrected = before.correcting(set, to: numbers)
        guard corrected != before else { return }
        if finished?.workoutSession.id == id {
            finished?.workoutSession = corrected
        }
        showInLog(corrected, over: before)
        // A read of the log under way, begun before this write, reads again after it.
        finishes += 1
        workoutSessionWrites.yield(.fix(corrected))
        if finished?.workoutSession.id == id {
            // The link joins the Watch's late sets to this one, not to the one before it.
            onWorkoutChange.forEach { $0(.save(corrected)) }
        }
    }

    /// Takes the Watch's heart rate through workout session `id`; dropped for any but the one just
    /// finished. Kept in memory alone: nothing shows it or stores it.
    public func take(_ readings: [HeartRate], of id: WorkoutSession.ID) {
        guard finished?.workoutSession.id == id else { return }
        finished?.take(readings)
    }
}
