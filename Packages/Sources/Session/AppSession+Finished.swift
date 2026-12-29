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

    /// How many of a workout's logs its menu lists: what fits without scrolling.
    static let listedLogs = 8

    /// The times through the saved workout `id`, the newest first, for its Logs: its own by the
    /// workout they were started on, so whatever it was called then, and as many as the menu
    /// lists, `shown`, the one on the page, among them however old. None until the log is read.
    public func logs(
        of id: Workout.ID,
        showing shown: WorkoutSession.ID? = nil,
    ) -> [WorkoutSession] {
        let times = (log?.workoutSessions ?? []).filter { $0.workoutID == id }
        let newest = times.prefix(Self.listedLogs)
        guard let older = times.dropFirst(newest.count).first(where: { $0.id == shown })
        else { return Array(newest) }
        return newest.dropLast() + [older]
    }

    /// Opens a finished workout where the app is, from Logs: in the place of the workout, or of the
    /// page showing, so back goes where it did from there. Nothing leaves a workout in progress.
    public func openLog(_ id: WorkoutSession.ID) {
        guard workoutSession == nil, !isHeldStill else { return }
        if case .workoutSession = screen {
            openWorkoutSession(id)
        } else {
            logInPlace = id
        }
    }

    /// Back from a log opened in the workout's place (`openLog(_:)`), to the workout.
    public func closeLog() {
        logInPlace = nil
    }

    /// From a finished workout's day: opens the workout it was a time through. Just finished, the
    /// screen it was done on turns back into it, as one it was opened over does; from Log, it is
    /// pushed onto the workout session, where back returns.
    public func editWorkout(of workoutSession: WorkoutSession, weightUnit: WeightUnit) async {
        guard logInPlace == nil || screen == .finished else {
            closeLog()
            return
        }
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
