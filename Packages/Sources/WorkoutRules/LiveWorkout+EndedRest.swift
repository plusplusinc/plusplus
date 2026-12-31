import Foundation

extension LiveWorkout {
    /// Whether the rest after the last set logged is over at `now` for good, as an edit then
    /// keeps it (`keepingRestOver(for:at:)`): up on a set, or coming up to one, it has ended, or
    /// there was none. A rest still running, or past the last set, a set added after it, is the
    /// edit's to change.
    func isRestOver(at now: Date) -> Bool {
        switch situation(at: now) {
        case .comingUp, .countingIn, .doing: true
        case .notStarted, .resting, .allLogged, .nothingToDo: false
        }
    }

    /// The workout session with the rest after the last set logged put away where it is over
    /// (`isRestOver(at:)`) and `edited` would change it, so no edit to the plan brings it back:
    /// marked as skipped a skip's hold before its log (`LoggedSet.restSkippedAt`), which
    /// `rest()` reads as none. Once over, nothing is left of it to draw, run, or tap: the
    /// phone's screen, which moves on from a rest gone, the Watch, and the Lock Screen card all
    /// stay on the set. An edit that leaves it alone, a note or a weight, stores nothing, and
    /// once marked, later edits, a ruler's every step, store nothing new for it. A ruler dragged
    /// below the time rested ends a running rest here as the phone's screen already does.
    func keepingRestOver(for edited: Workout, at now: Date) -> WorkoutSession {
        guard isRestOver(at: now), let last = workoutSession.sets.last,
              last.restSkippedAt == nil, let start = last.clockWhenLogged,
              LiveWorkout(workout: edited, workoutSession: workoutSession).rest() != rest()
        else { return workoutSession }
        var kept = workoutSession
        kept.sets[kept.sets.count - 1].restSkippedAt = start - Self.skipHold
        return kept
    }
}
