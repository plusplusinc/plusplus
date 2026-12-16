import Foundation

extension WorkoutPhase {
    /// At rest on a set: timed, at its count's `count`, or not, with none.
    static func atRest(on count: CountStage?) -> Self {
        count.map(timing) ?? .running
    }

    /// At rest on the set `situation` is on: in its "Start in", a timed set counting, or up.
    static func atRest(in situation: WorkoutSituation) -> Self {
        switch situation {
        case .countingIn: .timing(.startIn)
        case .doing(_, .some): .timing(.counting)
        default: .running
        }
    }

    /// A held set's beat is over: the line rolls on, and the workout is at rest on the next set,
    /// in `situation`, its count begun as it shows.
    @discardableResult
    public mutating func rollOn(in situation: WorkoutSituation) -> Bool {
        guard case .held = self else { return false }
        self = .atRest(in: situation)
        return true
    }

    /// "Start in" has run to 0: a timed set counts, and a reps set
    /// stands as one with no "Start in" does. Only from "Start in".
    @discardableResult
    public mutating func startCount(isTimed: Bool) -> Bool {
        guard self == .timing(.startIn) else { return false }
        self = isTimed ? .timing(.counting) : .running
        return true
    }

    /// After any write of `live` under the screen at rest: where an edit (a row added, deleted,
    /// moved, changed to reps or to a time) began a count, in its "Start in", whose end the
    /// count's watch draws; where it took the current set's count away, up. Otherwise
    /// unchanged: a "Start in" just run out is its watch's to end, so a name typed then leaves
    /// it be. Only at rest, never mid-sequence, whose own landing takes the count.
    @discardableResult
    public mutating func settleCount(on live: LiveWorkout?, at now: Date) -> Bool {
        guard isAtRest else { return false }
        let settled: Self
        if live?.setCount == nil {
            settled = .running
        } else if case .countingIn = live?.situation(at: now) {
            settled = .timing(.startIn)
        } else {
            return false
        }
        guard settled != self else { return false }
        self = settled
        return true
    }

    /// Whether the workout is at rest on a set, timed or not: the key's tap is the set's.
    public var isAtRest: Bool {
        self == .running || timing != nil
    }

    /// The timed set's count while the workout is at rest on one.
    public var timing: CountStage? {
        guard case let .timing(stage) = self else { return nil }
        return stage
    }

    /// The count End came in, drawn as it stood until the workout goes.
    public var endingCount: CountStage? {
        guard case let .ending(ending) = self else { return nil }
        return ending.count
    }

    /// The count as drawn: at rest on it, or as End found it until the workout goes.
    public var drawnCount: CountStage? {
        timing ?? endingCount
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
