import Foundation

/// Where the set the workout screen draws as current stands: the shown workout's situation
/// (`WorkoutSituation`), as far as the phase has drawn it. The key, the figures' slot, the
/// key's fill, and the count's watch read it, so they never disagree on where the set is.
public enum SetStanding: Equatable, Sendable {
    /// Just logged and still drawn: a timed one's count held where its log stopped it, nil for
    /// a reps set.
    case logged(LoggedCount?)
    /// A count due, the screen on its way to the set, or a rest skipped: "Start in" held full.
    case comingUp
    /// "Start in" runs, or holds where a pause or End found it.
    case countingIn(SetCount)
    /// Up: a timed set counts, nil for a reps set, which takes its log.
    case doing(TimedSet?)
}

extension WorkoutPhase {
    /// Where the set drawn as current stands, on `shown`, the workout as drawn, with `stored`'s
    /// logs, at `moment` (`drawnMoment`): nil where nothing is drawn of it, as through a rest
    /// whose keys show. A count whose start is still ahead of `moment` is never drawn as up,
    /// whatever the phase says: an edit that begins a fresh count stores it in one update and
    /// settles the phase in another, and the screen is drawn between them, the running count's
    /// copy then reading the fresh one (1:06 on a minute's plank made per side).
    public func standing(shown: LiveWorkout?, stored: LiveWorkout?, at moment: Date)
        -> SetStanding?
    {
        if let logged = loggedAndDrawn {
            return .logged(stored?.loggedCount(of: logged))
        }
        guard let shown else { return nil }
        switch self {
        case .countingIn:
            return shown.setCount.map(SetStanding.countingIn) ?? .comingUp
        case .running:
            if let count = shown.setCount,
               count.startClock > shown.workoutSession.clock(at: moment)
            {
                return .countingIn(count)
            }
            return Self.up(on: shown)
        // As End found it, until the workout goes.
        case let .ending(ending) where ending.tookOver == .countingIn:
            return shown.setCount.map(SetStanding.countingIn) ?? .comingUp
        case let .ending(ending) where ending.tookOver == .up:
            return Self.up(on: shown)
        default:
            return onTheWay(to: shown, stored: stored)
        }
    }

    /// Up at rest on `shown`'s set: a timed set's count, or a reps set's log. A timed set with
    /// no count begun stands nowhere yet: until its arrival begins one, nothing of a count is
    /// drawn, and the key takes a log.
    private static func up(on shown: LiveWorkout) -> SetStanding? {
        if let timed = shown.timedSet {
            return .doing(timed)
        }
        return shown.isOnTimedSet ? nil : .doing(nil)
    }

    /// Whether Skip rest has cut `rest`, as the workout drawn stores it
    /// (`LoggedSet.restSkippedAt`): `stored`, the one in progress, or the one End took.
    func isSkipped(_ rest: Resting, stored: LiveWorkout?) -> Bool {
        guard let last = (stored?.workoutSession ?? drawnWorkoutSession)?.sets.last
        else { return false }
        return last.planned == rest.set && last.restSkippedAt != nil
    }

    /// Off rest and not ended at rest: a rest drawn, out of a rest, or on the way to the set.
    private func onTheWay(to shown: LiveWorkout, stored: LiveWorkout?) -> SetStanding? {
        if let rest = drawnRest, rest.beat < .returning {
            // A skipped rest, holding its time, waits on the set.
            return isSkipped(rest, stored: stored) ? .comingUp : nil
        }
        guard let set = shown.currentSet else { return nil }
        if isLeavingRest {
            // The count begun out of the rest: after time away it opens on a "Start in" from
            // then, where the plan has none (`beginningCount(at:)`).
            if let count = shown.setCount, let rest = shown.rest() {
                return count.startClock > rest.leaveClock
                    ? .countingIn(count) : .doing(shown.timedSet)
            }
            return shown.workout.startIn(before: set) > 0 ? .comingUp : .doing(nil)
        }
        guard isMovingOn || isOnWayIn else { return nil }
        return shown.isCountDue ? .comingUp : .doing(nil)
    }
}
