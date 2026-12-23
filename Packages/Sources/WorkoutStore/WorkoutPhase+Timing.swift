import Foundation

extension WorkoutPhase {
    /// At rest on the set `situation` is on: in its "Start in", else up.
    static func atRest(in situation: WorkoutSituation) -> Self {
        if case .countingIn = situation {
            return .countingIn
        }
        return .running
    }

    /// A held set's beat is over: the line rolls on, and the workout is at rest on the next set,
    /// in `situation`, its count begun as it shows.
    @discardableResult
    public mutating func rollOn(in situation: WorkoutSituation) -> Bool {
        guard case .held = self else { return false }
        self = .atRest(in: situation)
        return true
    }

    /// "Start in" has run to 0: the set is up, a timed one counting, a reps one standing as one
    /// with no "Start in" does. Only from "Start in", once.
    @discardableResult
    public mutating func startCount() -> Bool {
        guard self == .countingIn else { return false }
        self = .running
        return true
    }

    /// After any write of `live` under the screen at rest, whose set had `count` before it:
    /// where an edit (a row added, deleted, moved, changed to reps or to a time) leaves the set
    /// on a "Start in", in it, whose end the count's watch draws; where it took the count away,
    /// or put another in its place already counting, up. Otherwise unchanged: a "Start in" just
    /// run out is its watch's to end, so a name typed then leaves it be. Only at rest, never
    /// mid-sequence, whose own landing takes the count.
    @discardableResult
    public mutating func settleCount(
        on live: LiveWorkout?,
        from count: SetCount?,
        at now: Date,
    ) -> Bool {
        guard isAtRest else { return false }
        let settled: Self
        if case .countingIn = live?.landing(at: now) {
            settled = .countingIn
        } else if live?.setCount == nil || live?.setCount != count {
            settled = .running
        } else {
            return false
        }
        guard settled != self else { return false }
        self = settled
        return true
    }

    /// Whether the workout is at rest on a set, timed or not: the key's tap is the set's.
    public var isAtRest: Bool {
        self == .running || self == .countingIn
    }

    /// Whether the key takes a log: only at rest, never during "Start in", on a reps set or a
    /// timed one, since the set hasn't begun (decided 2026-11-23). While a set is held, a second
    /// tap in its beat, as a double tap would be, is dropped; while the workout moves on, the
    /// stored workout is already past the set drawn as current, and a log taken then would land
    /// on a set, or an exercise, not yet shown.
    public var takesLog: Bool {
        self == .running
    }

    /// Where End took over at rest, while ending: drawn as it stood until the workout goes.
    public var endingTookOver: Ending.AtRest? {
        guard case let .ending(ending) = self else { return nil }
        return ending.tookOver
    }

    /// Coming back to a set out of a rest, whose end began the set's count: within one exercise
    /// as it swaps back, or on a move, or with no motion a fade, from the rest's word. A set then
    /// is in its "Start in" or, timed with none due, already counts.
    public var isLeavingRest: Bool {
        if case .fadingOn(_, _, true) = self {
            return true
        }
        return resting?.beat == .returning || move?.isFromRest == true
    }

    /// The set just logged, still drawn: held, moving on until the rows shift, closing, fading
    /// on, or before its rest shows. A timed one keeps its count where the log stopped it.
    public var loggedAndDrawn: PlannedSet? {
        switch self {
        case let .held(set), let .closing(set, _), let .fadingOn(set, _, false): set
        case let .marking(marking): marking.set
        case let .movingOn(move) where move.beat < .shifting && !move.isFromRest: move.set
        case let .resting(rest) where rest.beat == .logged: rest.set
        default: nil
        }
    }
}
