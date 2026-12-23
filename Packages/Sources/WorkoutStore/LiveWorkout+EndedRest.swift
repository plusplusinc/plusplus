import Foundation

extension LiveWorkout {
    /// The workout session, edited from `before` at `now`, with the rest after the last set
    /// logged kept over where `before` had it over: up on a set or coming up to one, a plan
    /// that would run that rest again at `now`, a longer one, a row moved or removed, a
    /// superset joined or left, keeps it the length it ran, through the set's
    /// `LoggedSet.restAdjustment`, none where it had none. So it leaves where it left, and
    /// every reader (the phone, the Watch, the Lock Screen card, a relaunch) finds the set it
    /// was on, while a tap the other device made before the edit, heard after it, lands as it
    /// would have. A rest running before the edit is the edit's to change. Past the last set,
    /// a set added after it rests as it should (`WorkoutEvent`).
    func keepingRestOver(from before: LiveWorkout, at now: Date) -> WorkoutSession {
        switch before.situation(at: now) {
        case .comingUp, .countingIn, .doing: break
        case .notStarted, .resting, .allLogged, .nothingToDo: return workoutSession
        }
        guard case let .resting(rest) = situation(at: now) else { return workoutSession }
        let gap = Self.running(rest: workout.rest(after: rest.after, before: rest.next))
        var kept = workoutSession
        let last = kept.sets.count - 1
        guard let ran = before.rest() else {
            // None before: none after, as one skipped at the log leaves with it, so its 0:00
            // holds for no one.
            kept.sets[last].restAdjustment = -gap
            kept.sets[last].restSkippedAt = rest.startClock - Self.skipHold
            return kept
        }
        kept.sets[last].restAdjustment = ran.length - gap
        return kept
    }
}
