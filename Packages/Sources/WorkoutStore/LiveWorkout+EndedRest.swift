import Foundation

extension LiveWorkout {
    /// Whether the rest after the last set logged is over at `now` for good, as an edit then
    /// keeps it (`keepingRestOver(for:at:)`): up on a set, or coming up to one, it has ended,
    /// or there was none. A rest still running, or past the last set, a set added after it, is the
    /// edit's to change.
    public func isRestOver(at now: Date) -> Bool {
        switch situation(at: now) {
        case .comingUp, .countingIn, .doing: true
        case .notStarted, .resting, .allLogged, .nothingToDo: false
        }
    }

    /// The workout session with the rest after the last set logged marked over where it is
    /// (`isRestOver(at:)`) and `edited` changes it, so no edit to the plan brings it back: an
    /// edit that leaves it alone, a note or a weight, stores nothing. As a Skip rest tap marks it
    /// (`LoggedSet.restSkippedAt`), dated to leave where it left (`WorkoutRest.leaveClock`), or,
    /// with none, at its log, which reads as none (`rest()`). Unchanged once marked, so each
    /// later edit, a ruler's every step, stores nothing new for it; and as a skipped rest takes
    /// no taps, a +15 s the other device made before the mark, heard after it, changes nothing.
    func keepingRestOver(for edited: Workout, at now: Date) -> WorkoutSession {
        guard isRestOver(at: now), let last = workoutSession.sets.last,
              last.restSkippedAt == nil, let start = last.clockWhenLogged
        else { return workoutSession }
        let ran = rest()
        guard LiveWorkout(workout: edited, workoutSession: workoutSession).rest() != ran
        else { return workoutSession }
        var kept = workoutSession
        let left = ran?.leaveClock ?? start
        kept.sets[kept.sets.count - 1].restSkippedAt = left - Self.skipHold
        return kept
    }
}
