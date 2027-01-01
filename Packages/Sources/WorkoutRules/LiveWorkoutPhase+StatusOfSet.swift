import Foundation

/// The status of the set the workout screen draws as current: the shown workout's situation
/// (`LiveWorkoutSituation`), as far as the phase has drawn it. The key, the figures' slot, and
/// the key's fill read it, so they never disagree on it. The count's watch reads the phase, whose
/// "Start in" it ends (`startCount()`).
public enum StatusOfSet: Equatable, Sendable {
    /// Just logged and still drawn: a timed one's count held where its log stopped it, nil for
    /// a reps set.
    case logged(LoggedCount?)
    /// A count due, the screen on its way to the set, or a rest skipped: "Start in" held full.
    case comingUp
    /// "Start in" runs, or holds where a pause or End found it.
    case countingIn(SetCount)
    /// Up: a timed set counts, nil for a reps set, which takes its log. Nil for a timed set too
    /// out of a rest with no count begun, or whose rest an edit took away.
    case doing(TimedSet?)
}

extension LiveWorkoutPhase {
    /// The status of the set drawn as current, on `shown`, the workout as drawn, with `stored`'s
    /// logs, at `moment` (`drawnMoment`): nil where nothing is drawn of it, as through a rest
    /// whose keys show. A count whose start is still ahead of `moment` is never drawn as up,
    /// whatever the phase says: an edit that begins a fresh count stores it in one update and
    /// settles the phase in another, and the screen is drawn between them, the running count's
    /// copy then reading the fresh one (1:06 on a minute's plank made per side).
    public func statusOfSet(shown: LiveWorkout?, stored: LiveWorkout?, at moment: Date)
        -> StatusOfSet?
    {
        if let logged = loggedAndDrawn {
            return .logged(stored?.loggedCount(of: logged))
        }
        guard let shown else { return nil }
        switch self {
        case .countingIn:
            return shown.setCount.map(StatusOfSet.countingIn) ?? .comingUp
        case .running:
            if let count = shown.setCount,
               atRestStatus(on: shown.workoutSession, at: moment) == .countingIn
            {
                return .countingIn(count)
            }
            return Self.up(on: shown)
        // As End found it, until the workout goes.
        case let .ending(ending) where ending.tookOver == .countingIn:
            return shown.setCount.map(StatusOfSet.countingIn) ?? .comingUp
        case let .ending(ending) where ending.tookOver == .up:
            return Self.up(on: shown)
        case let .ending(ending) where ending.tookOver == .loggedEarly:
            let ended = shown.showing(ending.workoutSession)
            return .logged(ending.hidden.flatMap(ended.loggedCount(of:)))
        default:
            return onTheWay(to: shown, stored: stored)
        }
    }

    /// The workout End took from the store, with every set of it, shown as `shown`, the one drawn
    /// less those it hides; nil with none.
    func ended(in shown: LiveWorkout?) -> LiveWorkout? {
        shown.flatMap { drawnWorkoutSession.map($0.showing) }
    }

    /// At rest on a set, as it is drawn at `moment` and as End then finds it: in its "Start in"
    /// where the phase says so or `workoutSession`'s count has its start still ahead, else up.
    /// "Log early"'s beat is one too, so End keeps its key. Nil off rest. The count may be another
    /// set's: the status reads only the current set's.
    func atRestStatus(on workoutSession: WorkoutSession, at moment: Date) -> Ending.AtRest? {
        switch self {
        case .countingIn: return .countingIn
        case .loggingEarly: return .loggedEarly
        case .running:
            guard let count = workoutSession.count else { return .up }
            return count.startClock > workoutSession.clock(at: moment) ? .countingIn : .up
        case .idle, .starting, .held, .marking, .movingOn, .closing, .fadingOn, .resting,
             .leavingRest, .ending:
            return nil
        }
    }

    /// Up at rest on `shown`'s set: a timed set's count, or a reps set's log. A timed set with
    /// no count begun has no status yet: until its arrival begins one, nothing of a count is
    /// drawn, and the key takes a log.
    private static func up(on shown: LiveWorkout) -> StatusOfSet? {
        if let timed = shown.timedSet {
            return .doing(timed)
        }
        return shown.isOnTimedSet ? nil : .doing(nil)
    }

    /// Whether Skip rest has cut `rest`, as the workout drawn stores it
    /// (`LoggedSet.restSkippedAt`): `stored`, the one in progress, or the one End took. A tap
    /// lands at or after the log; an edit's mark, before it, put away a rest already over
    /// (`LiveWorkout.keepingRestOver(for:at:)`), which no skip cut.
    func isSkipped(_ rest: Resting, shown: LiveWorkout?, stored: LiveWorkout?) -> Bool {
        guard let last = (stored ?? ended(in: shown))?.workoutSession.sets.last
        else { return false }
        return last.planned == rest.set
            && last.restSkippedAt.map { $0 >= last.clockWhenLogged ?? $0 } == true
    }

    /// Off rest and not ended at rest: a rest drawn, out of a rest, or on the way to the set.
    private func onTheWay(to shown: LiveWorkout, stored: LiveWorkout?) -> StatusOfSet? {
        if let rest = drawnRest, rest.beat < .returning {
            // A skipped rest, holding its time, waits on the set.
            return isSkipped(rest, shown: shown, stored: stored) ? .comingUp : nil
        }
        guard let set = shown.currentSet else { return nil }
        if isLeavingRest {
            // The count begun out of the rest: after time away it opens on a "Start in" from
            // then, where the plan has none (`beginningCount(at:)`).
            if let count = shown.setCount, let rest = shown.rest() {
                return count.startClock > rest.leaveClock
                    ? .countingIn(count) : .doing(shown.timedSet)
            }
            return shown.startIn(before: set) > 0 ? .comingUp : .doing(nil)
        }
        guard isMovingOn || isOnWayIn else { return nil }
        return shown.isCountDue ? .comingUp : .doing(nil)
    }
}
