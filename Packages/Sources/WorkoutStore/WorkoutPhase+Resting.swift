import Foundation

extension WorkoutPhase {
    /// A rest after a set, from the log until it ends: between exercises, or between two sets of
    /// one (`isWithinExercise`), where the rest takes the place of the set's numbers.
    public struct Resting: Equatable, Sendable {
        /// The set logged.
        public let set: PlannedSet
        /// Whether the next exercise is above, back up a superset's loop, where the rest opens
        /// above its first member.
        public let isBack: Bool
        public let isWithinExercise: Bool
        public internal(set) var beat: Beat

        public enum Beat: Comparable, Sendable {
            /// Logged, and not yet drawn.
            case logged
            /// Drawn: the row left closing and the rest opening under it, or, within one
            /// exercise, the rest and the next set swapping places.
            case shown
            /// Between exercises, the pulse has landed at the rest, where the dot waits.
            case landed
            /// The change is over: nothing moves but the countdown and the dot.
            case settled
            /// Within one exercise, the rest over: the next set swapping back into the
            /// numbers' place.
            case returning
        }
    }

    /// At once, as the store stands, as the screen goes away (`init(resuming:at:)`). What the
    /// stopped sequence was playing is dropped, so the phase never says there is a workout the
    /// store doesn't hold, or none where it holds one.
    public mutating func settleAtOnce(resuming live: LiveWorkout?, at now: Date) {
        self = Self(resuming: live, at: now)
    }

    /// Where a screen opening on `live` is, as after a relaunch, by its situation at `now`
    /// (`LiveWorkout.situation(at:)`): out of a workout with none; in the rest after its last
    /// set, drawn and settled, while one runs, its hold at 0:00 included; in "Start in", or a
    /// timed set's count; else at rest on the next set, a count still due included. A rest
    /// toward a row moved above the set it follows, which the screen draws no rest for, is at
    /// rest on that row's set.
    public init(resuming live: LiveWorkout?, at now: Date) {
        guard let live else {
            self = .idle
            return
        }
        switch live.situation(at: now) {
        case .notStarted:
            self = .idle
        case let .resting(rest):
            guard let drawn = Self.settledRest(after: rest.after, on: live, drawnOnly: true) else {
                self = .atRest(in: live.landing(at: now))
                return
            }
            self = .resting(drawn)
        case let situation:
            self = .atRest(in: situation)
        }
    }

    /// The rest after `set`, drawn and settled, toward the set `live` now leads to from it: the
    /// next exercise's, above or below, or the same exercise's next. Nil with nothing left to
    /// do, or, `drawnOnly`, toward a row moved above the set it follows, which the screen draws
    /// no rest for (`LiveWorkout.rests(after:leadingTo:)`).
    static func settledRest(after set: PlannedSet, on live: LiveWorkout, drawnOnly: Bool)
        -> Resting?
    {
        let step = live.hiding([set]).step(logging: set)
        guard step != .last, !drawnOnly || live.rests(after: set, leadingTo: step) else {
            return nil
        }
        var isBack = false
        if case let .nextExercise(_, way) = step {
            isBack = way.isBack
        }
        return Resting(
            set: set,
            isBack: isBack,
            isWithinExercise: step == .nextSet,
            beat: .settled,
        )
    }

    /// Within one exercise, the swap back is over: the next set is up, in `situation`, its count
    /// begun as the rest ended.
    @discardableResult
    public mutating func settleReturn(in situation: WorkoutSituation) -> Bool {
        guard case let .resting(rest) = self, rest.beat == .returning else { return false }
        self = .atRest(in: situation)
        return true
    }

    /// Between exercises, the move into the rest has landed: the dot waits at the rest.
    @discardableResult
    public mutating func landRest() -> Bool {
        guard case var .resting(rest) = self, !rest.isWithinExercise, rest.beat == .shown
        else { return false }
        rest.beat = .landed
        self = .resting(rest)
        return true
    }

    /// A rest's opening is over: the row left has closed.
    @discardableResult
    public mutating func settleRest() -> Bool {
        guard case var .resting(rest) = self, rest.beat == .shown || rest.beat == .landed
        else { return false }
        rest.beat = .settled
        self = .resting(rest)
        return true
    }

    /// A rest is over: the move to the next exercise plays from the rest as a move with no rest
    /// does from its log, or with no motion (`moves`), fades on, called inside the fade: the set
    /// stays shown, as the rest drew it. Hidden again, the finished exercise stood grown as the
    /// current one for the frames before the fade. Only once the rest is drawn and, between
    /// exercises, the move into it over.
    @discardableResult
    public mutating func endRest(moves: Bool = true) -> Bool {
        guard case var .resting(rest) = self, rest.beat < .returning,
              rest.beat >= (rest.isWithinExercise ? .shown : .settled)
        else { return false }
        guard !rest.isWithinExercise else {
            rest.beat = .returning
            self = .resting(rest)
            return true
        }
        guard moves else {
            self = .fadingOn(rest.set, isShown: true, isFromRest: true)
            return true
        }
        // Out of a rest, the next round shows from the start, its words arriving with its
        // segments and figures: held on the round just done, the caption read "Round 1 of 3" over
        // the next round's green segment for half a second. So a move back into a later round
        // goes as `.back`, which holds no round.
        self = .movingOn(Move(
            set: rest.set,
            way: rest.isBack ? .back : .onward,
            beat: .shown,
            isFromRest: true,
        ))
        return true
    }

    /// From Start's press until the first exercise has grown: the key is Start's.
    public var isStarting: Bool {
        self == .starting(.pressed) || self == .starting(.growing)
    }

    /// Every beat of Start, from its press until the workout's key comes up: wider than
    /// `isStarting`, with the beat after the first exercise has landed and, with no motion, the
    /// crossfade. The screen is on its way to the first set, not yet at rest on it.
    public var isOnWayIn: Bool {
        guard case .starting = self else { return false }
        return true
    }

    /// The set logged that stays on its exercise, shown as still to do until the line rolls on.
    public var held: PlannedSet? {
        guard case let .held(set) = self else { return nil }
        return set
    }

    /// As a workout session ends, the one ending, as it was, until its time has faded: the time
    /// key's glass stays in the bar while the time fades out of it.
    public var endingWorkoutSession: WorkoutSession? {
        guard case let .ending(ending) = self, ending.beat < .timeGone else { return nil }
        return ending.workoutSession
    }

    /// The rest under way, if one is.
    public var resting: Resting? {
        guard case let .resting(rest) = self else { return nil }
        return rest
    }

    /// The move to another exercise under way, if one is.
    public var move: Move? {
        guard case let .movingOn(move) = self else { return nil }
        return move
    }

    /// The set whose words the key keeps while the workout moves on from it: a move's until the
    /// next row rolls on, a close's and a fade's until they are over, so the key changes with the
    /// row, not before it.
    public var keySet: PlannedSet? {
        switch self {
        case let .movingOn(move) where !move.hasRolled && !move.isFromRest: move.set
        case let .closing(set, _), let .fadingOn(set, _, false): set
        case let .marking(marking): marking.set
        default: nil
        }
    }
}
