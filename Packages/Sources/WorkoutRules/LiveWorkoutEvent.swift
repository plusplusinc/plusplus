import Foundation

/// Something that happens to a workout on this device: Start, a tap here or on the other
/// device, the screen coming to rest on a set, time passing, an edit to the plan. Every change
/// to a workout in progress is one, through `LiveWorkout.handling(_:at:)`.
///
/// The taps are `LiveWorkoutAction`, the link's vocabulary, which the other device replays at the
/// sender's date. The rest stay local: replayed on the other device, an arrival or time passing
/// would begin a count from that device's state, so what crosses the wire is their result
/// (`.beginCount`, `.log`). Start and an edit cross as the plan, never as an action.
///
/// From each situation (`LiveWorkoutSituation`), read before and after at the event's moment:
///
/// - `comingUp`: `arrived` or `startLanded` leads to `countingIn`, or to `doing` on a timed set
///   out of a rest over within `missedBy` with none due. `timePassed` begins the count only out
///   of a rest over (`comingUp` covers a rest's end not yet noticed); with no rest before the
///   set, it changes nothing.
/// - `countingIn`: its end leads to `doing` by the clock alone; nothing is stored.
/// - `doing`: `did(.log(current))` leads to `resting`, `comingUp`, `doing` (the same exercise's
///   next set, none due), or `allLogged`; on a timed set, `timePassed` at or past its end does
///   the same at its full time, and `did(.extendCount)` lengthens it.
/// - `resting`: `did(.extendRest)` lengthens it, `did(.skipRest)` ends it `skipHold` after the
///   tap, and `timePassed` past its leave leads to the next set's situation.
/// - `allLogged`, `nothingToDo`: `edited` with a set added leads back to that set, `resting`
///   included where the last logged set's rest has not run out.
/// - Any in progress: `did(.jump)` leads to the set jumped to, and `did(.unlog)` to the set taken
///   back or stays on the current one: `resting` where a rest was running, and never where none
///   was; else `comingUp`, or `doing` with no count due.
/// - Any in progress: `did(.log)` logs any set not yet logged, in any situation; "Start in"
///   taking no log is the key's (`LiveWorkoutPhase.takesLog`), not this rule's. `did(.beginCount)`
///   adopts a count for the current set when none earlier is held. `did(.pause)` and
///   `did(.resume)` keep the situation, as `did(.change)` does, changing a logged set's
///   numbers. `edited` from `comingUp`, `countingIn`, or `doing` never leads to `resting`: the
///   rest before the set stays over (`keepingRestOver(for:at:)`); during a rest it changes the
///   rest, and one it ends is over, but a swap to another exercise leaves it as it is
///   (`holdingRest(for:at:)`). `edited` drops a count whose set's measure flipped, or whose
///   exercise was swapped for a timed one; from `countingIn`, `doing`, `allLogged`, or
///   `nothingToDo`, with the screen at rest, it then begins the count due
///   (`beginningCount(at:)`), so a set it leaves coming up leads to `countingIn` or `doing`; from
///   `comingUp` or `resting`, or on the screen's way to a set (a move out of a rest included,
///   whose situation is already the next set's), the screen's arrival or the rest's end begins it.
///   `did(.finish)` and `did(.discard)` lead to `notStarted`; `start` changes nothing.
///
/// No event settles time first, so the phone and the Watch's replay of the same action store
/// the same thing.
public enum LiveWorkoutEvent: Equatable, Sendable {
    /// Start on the workout: the session builds the workout session.
    case start(Workout.ID)
    /// A tap, here or on the other device: the facts both devices replay.
    case did(LiveWorkoutAction)
    /// The screen has come to rest on the current set (`LiveWorkout.beginningCount(at:)`).
    case arrived
    /// Start has landed on the first set (`LiveWorkout.landingStart(at:)`).
    case startLanded
    /// The clock reached, or passed, a deadline (`LiveWorkout.settlingTime(at:)`).
    case timePassed
    /// The open workout changed under the run. `isOnTheWay`: the screen was not at rest on a
    /// set (Start, a log's beats, a rest, a move, End), so what it lands on next begins the
    /// count due, at full time from the landing, and the edit leaves it.
    case edited(Workout, isOnTheWay: Bool = false)
}

extension LiveWorkout {
    /// The workout after `event` at `now`; nil once discarded. Unchanged where the event no
    /// longer applies. A workout already ended is the session's to refuse: it holds none.
    public func handling(_ event: LiveWorkoutEvent, at now: Date) -> LiveWorkout? {
        guard !isShown() else { return self }
        var handled = self
        switch event {
        case .start:
            return self
        case let .did(action):
            guard let applied = applying(action, at: now) else { return nil }
            handled.workoutSession = applied
        case .arrived:
            handled.workoutSession = beginningCount(at: now)
        case .startLanded:
            handled.workoutSession = landingStart(at: now)
        case .timePassed:
            handled.workoutSession = settlingTime(at: now)
        case let .edited(edited, isOnTheWay):
            handled.workoutSession = stayingPut(for: edited)
            handled.workoutSession = handled.keepingRestOver(for: edited, at: now)
            handled.workoutSession = handled.holdingRest(for: edited, at: now)
            handled.workoutSession = handled.droppingCount(for: edited)
            handled.workoutSession = handled.droppingOwnNumbers(for: edited)
            handled.workout = edited
            if !isOnTheWay, beginsCountOnEdit(at: now) {
                handled.workoutSession = handled.beginningCount(at: now)
            }
        }
        return handled
    }

    /// The workout as a device catches up with time at `now`: time passing, then at rest on
    /// the set, so a timed set run out is logged and the next count begun.
    public func catchingUp(at now: Date) -> LiveWorkout? {
        handling(.timePassed, at: now)?.handling(.arrived, at: now)
    }

    /// Whether an edit at `now` begins the count due after it: up on a set, or past the last,
    /// the screen is at rest, so a set the edit makes current, or changes to reps or to a
    /// time, opens on its "Start in" from the edit. Coming up to a set, or resting before one,
    /// its count is the screen's arrival's, or the rest's end's, to begin.
    private func beginsCountOnEdit(at now: Date) -> Bool {
        switch situation(at: now) {
        case .countingIn, .doing, .allLogged, .nothingToDo: true
        case .notStarted, .comingUp, .resting: false
        }
    }
}
