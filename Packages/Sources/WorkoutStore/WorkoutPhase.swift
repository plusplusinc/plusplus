import Foundation

/// Where the workout screen is in a workout's sequence: not in progress, starting, at rest,
/// showing a set just logged, which stays on its exercise, moves on to another, or closes the
/// workout's last, or ending. A log is stored at once; the phase says what the screen still has
/// to show of it, so the screen draws the workout without it until its motion shows it. End
/// takes over from any phase with a workout.
///
/// Each transition changes the phase only from the phase it belongs to, and otherwise does
/// nothing and returns false: a beat that comes out of turn, or after its sequence was stopped,
/// changes nothing.
public enum WorkoutPhase: Equatable, Sendable {
    /// No workout.
    case idle
    /// From Start's press until the workout's key has come up.
    case starting(StartBeat)
    /// A workout, at rest on a set that is up: the key takes a log, a timed set's early while
    /// its count runs, which the stored workout says (`statusOfSet(shown:stored:at:)`).
    case running
    /// "Log early" tapped, its log stored but not yet shown: the set is drawn stopped at the tap
    /// while its key fills, then its log enters as any other (`logEarly(_:storing:)`).
    case loggingEarly(PlannedSet)
    /// A workout at rest on a set's "Start in", reps or timed: it is still drawn, until the
    /// count's watch ends it inside its own animation (`startCount()`). A hold on the stored
    /// count's answer, not a copy of it: the key takes no log.
    case countingIn
    /// A set logged that stays on its exercise, not yet shown: the line rolls on after a beat.
    case held(PlannedSet)
    /// A set logged that moves the workout on to another exercise, or into a rest before one:
    /// drawn done on its own row, which stays current, before what the log leads to plays
    /// (`leadsTo`), which `show()` goes on to.
    case marking(Marking)
    /// A set logged that moves the workout on to another exercise, with the pulse's motion.
    case movingOn(Move)
    /// The workout's last planned set, logged: its row closes. `isShown` once its motion has
    /// shown it.
    case closing(PlannedSet, isShown: Bool)
    /// With no motion, a set logged that moves the workout on, or past its last set, in one
    /// fade. `isShown` once the fade has shown it. `isFromRest` where the fade plays at the end
    /// of the rest after it, as a move from the rest's word does (`Move.isFromRest`).
    case fadingOn(PlannedSet, isShown: Bool, isFromRest: Bool = false)
    /// From End's choice until Start has come back up: the workout as it was, for the bar.
    case ending(Ending)
    /// A set logged that moves the workout on to another exercise after a rest: the row left
    /// closes, the rest counts down under it, and at its end the move goes on from its landing.
    case resting(Resting)

    /// Start's beats: `pressed`, then `growing` and `landed`, or with no motion `fadingIn`.
    /// `pressed` covers the hold after the press and the scroll to the
    /// first exercise: nothing is drawn differently between them.
    public enum StartBeat: Equatable, Sendable {
        /// Pressed: no workout yet.
        case pressed
        /// The workout exists, and the first exercise grows into the current one.
        case growing
        /// The grow has landed: Start has gone, its room kept, for one turn before the workout's
        /// key comes up.
        case landed
        /// With no motion, the list crossfades into the workout, Start gone with its room.
        case fadingIn
    }

    /// A workout ending, from End's choice until Start comes back.
    public struct Ending: Equatable, Sendable {
        /// The workout session as it was, whose time fades out of its key.
        public let workoutSession: WorkoutSession
        /// When End came: the rest drawn holds where it stood then (`drawnEnd`).
        public let date: Date
        /// A set logged but not yet drawn when End came, kept hidden so the screen stays as drawn
        /// until the workout goes.
        public let hidden: PlannedSet?
        public fileprivate(set) var beat: Beat = .began
        /// Whether the list still draws the workout as it was: from End's choice, which ends the
        /// stored workout at once, until the list shrinks or crossfades out of it.
        public internal(set) var drawsLiveWorkout = true
        /// The rest showing when End came, drawn until the workout goes (`drawnRest`).
        public internal(set) var rest: Resting?
        /// The set's status when End took over at rest on it, drawn so until the workout
        /// goes: switched to the stored workout, the slot changed as it shrank. Nil where End
        /// took over a phase not at rest.
        public internal(set) var tookOver: AtRest?

        /// At rest on a set, as End found it.
        public enum AtRest: Equatable, Sendable {
            /// In its "Start in".
            case countingIn
            /// Up: a timed set counting, or a reps set.
            case up
            /// "Log early" just tapped, its key filling.
            case loggedEarly
        }

        /// An ending's beats, in order.
        public enum Beat: Comparable, Sendable {
            /// Begun: the key still in its bar. A finish rests here, under its "++" and the trip
            /// to Log, until the screen goes (`isEndBegun`).
            case began
            /// The key leaving, its room with it.
            case keyLeaving
            /// The time has faded out of its key, which goes.
            case timeGone
        }
    }

    /// How the key is gone from its bar.
    public enum KeyGone: Equatable, Sendable {
        /// At Start, from the grow's end until the workout's key comes up: its room in the bar
        /// stays, so the list's bottom inset doesn't change as Start goes and the next key comes.
        case keepingRoom
        /// At a workout's end, or Start's crossfade with no motion: its room goes with it.
        case givingUpRoom
    }

    /// A move from one exercise to another, from the log until the next has grown and its parts
    /// have come in.
    public struct Move: Equatable, Sendable {
        /// The set logged.
        public let set: PlannedSet
        /// Which way it goes, onward or back, and whether back into a later round.
        public let way: MoveWay
        public internal(set) var beat: Beat
        /// Whether the move sets off from a rest, whose row has already closed: the key comes
        /// back with the next set's words, not the set logged's.
        public internal(set) var isFromRest = false

        /// A move's beats, in order.
        public enum Beat: Comparable, Sendable {
            /// Logged, and not yet drawn.
            case logged
            /// Drawn: its motion is under way.
            case shown
            /// The pulse has landed on the next row's node, which lights.
            case landed
            /// The rows have started to shift: from here the row left is shrinking.
            case shifting
            /// The next row shows its own set, rolled on from the round just done.
            case rolled
        }

        /// Whether the pulse has landed on the next row's node.
        public var isLanded: Bool {
            beat >= .landed
        }

        /// Whether the next row shows its own set: until then, the key keeps the set logged's
        /// words.
        public var hasRolled: Bool {
            beat == .rolled
        }

        /// Whether the next row still shows the round just done, rather than its own: back into a
        /// later round, its first member does until the move rolls it on.
        public var holdsRound: Bool {
            way.startsRound && !hasRolled
        }

        /// Whether the next row is above the one left: round a superset's loop, or to a row moved
        /// above.
        public var isBack: Bool {
            way.isBack
        }
    }

    // MARK: Transitions

    /// Start is pressed. Only out of a workout.
    @discardableResult
    public mutating func pressStart() -> Bool {
        step(from: .idle, to: .starting(.pressed))
    }

    /// The workout exists, and the first exercise grows.
    @discardableResult
    public mutating func grow() -> Bool {
        step(from: .starting(.pressed), to: .starting(.growing))
    }

    /// The grow has landed: Start has gone, its room kept.
    @discardableResult
    public mutating func landStart() -> Bool {
        step(from: .starting(.growing), to: .starting(.landed))
    }

    /// With no motion, the workout exists and the list crossfades into it.
    @discardableResult
    public mutating func fadeIn() -> Bool {
        step(from: .starting(.pressed), to: .starting(.fadingIn))
    }

    /// Start is over: the workout's key comes up, at rest on the first set, in `situation`, its
    /// count begun as it lands.
    @discardableResult
    public mutating func run(in situation: WorkoutSituation) -> Bool {
        guard self == .starting(.landed) || self == .starting(.fadingIn) else { return false }
        self = .atRest(in: situation)
        return true
    }

    /// End, with `workout` as it was: from any phase with a workout, whatever was playing. A set
    /// not yet drawn stays hidden, so the screen stays as drawn: a held set, a close's or a fade's
    /// not yet shown, and a move's until its rows start to shift, hidden again where it had
    /// shown, so what End moves, it moves from where it is drawn. A rest drawn holds where it
    /// stood at `date`.
    @discardableResult
    public mutating func end(_ workoutSession: WorkoutSession, at date: Date = .now) -> Bool {
        guard canEnd else { return false }
        let hidden: PlannedSet? = switch self {
        case .idle, .starting, .running, .countingIn, .closing(_, true), .fadingOn(_, true, _),
             .ending:
            nil
        case let .loggingEarly(set), let .held(set), let .closing(set, false),
             let .fadingOn(set, false, _):
            set
        case let .marking(marking):
            marking.set
        case let .movingOn(move):
            move.beat < .shifting ? move.set : nil
        case let .resting(rest):
            rest.beat == .logged ? rest.set : nil
        }
        var ending = Ending(workoutSession: workoutSession, date: date, hidden: hidden)
        ending.rest = resting.flatMap { $0.beat >= .shown ? $0 : nil }
        ending.tookOver = atRestStatus(on: workoutSession, at: date)
        self = .ending(ending)
        return true
    }

    /// The key leaves as the workout ends.
    @discardableResult
    public mutating func keyLeaves() -> Bool {
        advanceEnding(from: .began, to: .keyLeaving)
    }

    /// The time has faded out of its key.
    @discardableResult
    public mutating func timeFades() -> Bool {
        advanceEnding(from: .keyLeaving, to: .timeGone)
    }

    /// The end is over: Start comes back.
    @discardableResult
    public mutating func rest() -> Bool {
        guard case let .ending(ending) = self, ending.beat == .timeGone else { return false }
        self = .idle
        return true
    }

    /// `set` was logged and stored, leading to `step`. Only at rest, or from its "Log early".
    /// `moves`: whether the screen plays motion; with none, a step to another exercise, or past
    /// the last set, is one fade. `rests`: whether a rest runs before the step to another
    /// exercise. A step to another exercise, a superset member's or an exercise's last set, into
    /// a rest or not, is first marked (`marked`): the set drawn done on its row, which stays
    /// current, until `show()` plays what it leads to. Without the mark an exercise's last set
    /// left green, and the maintainer found the move sudden (2026-12-15).
    @discardableResult
    public mutating func log(
        _ set: PlannedSet,
        leadingTo step: LiveWorkout.Step,
        rests: Bool = false,
        moves: Bool,
    ) -> Bool {
        guard takesLog || loggedEarly == set else { return false }
        if case .nextExercise = step {
            self = .marking(Marking(set: set, step: step, rests: rests, moves: moves))
        } else {
            enter(set, leadingTo: step, rests: rests, moves: moves)
        }
        return true
    }

    /// The set logged is drawn: called inside the transaction that shows it; from a mark, in what
    /// it leads to (`leadsTo`). A held set shows through `rollOn(in:)`.
    @discardableResult
    public mutating func show() -> Bool {
        switch self {
        case .marking:
            self = leadsTo
            return show()
        case var .movingOn(move) where move.beat == .logged:
            move.beat = .shown
            self = .movingOn(move)
        case let .closing(set, false):
            self = .closing(set, isShown: true)
        case let .fadingOn(set, false, isFromRest):
            self = .fadingOn(set, isShown: true, isFromRest: isFromRest)
        case var .resting(rest) where rest.beat == .logged:
            rest.beat = .shown
            self = .resting(rest)
        case .idle, .starting, .running, .loggingEarly, .countingIn, .held, .movingOn, .closing,
             .fadingOn, .resting, .ending:
            return false
        }
        return true
    }

    /// A move's pulse lands on the next row's node.
    @discardableResult
    public mutating func land() -> Bool {
        advance(from: .shown, to: .landed)
    }

    /// A move's rows start to shift. Nothing is drawn from it; End reads it.
    @discardableResult
    public mutating func shift() -> Bool {
        advance(from: .landed, to: .shifting)
    }

    /// A move's next row rolls on to its own set.
    @discardableResult
    public mutating func roll() -> Bool {
        advance(from: .shifting, to: .rolled)
    }

    /// A move, a close, or a fade is over: back at rest, in `situation`, its count begun as the
    /// move lands.
    @discardableResult
    public mutating func settle(in situation: WorkoutSituation) -> Bool {
        switch self {
        case let .movingOn(move) where move.hasRolled:
            self = .atRest(in: situation)
        case .closing(_, true), .fadingOn(_, true, _):
            self = .atRest(in: situation)
        case .idle, .starting, .running, .loggingEarly, .countingIn, .held, .marking, .movingOn,
             .closing, .fadingOn, .resting, .ending:
            return false
        }
        return true
    }

    /// Whether there is a workout for End to end: none before Start's grow, and none once ending.
    private var canEnd: Bool {
        switch self {
        case .idle, .starting(.pressed), .ending: false
        case .starting(.growing), .starting(.landed), .starting(.fadingIn), .running,
             .loggingEarly, .countingIn, .held, .marking, .movingOn, .closing, .fadingOn,
             .resting: true
        }
    }

    private mutating func step(from phase: Self, to next: Self) -> Bool {
        guard self == phase else { return false }
        self = next
        return true
    }

    private mutating func advanceEnding(from beat: Ending.Beat, to next: Ending.Beat) -> Bool {
        guard case var .ending(ending) = self, ending.beat == beat else { return false }
        ending.beat = next
        self = .ending(ending)
        return true
    }

    private mutating func advance(from beat: Move.Beat, to next: Move.Beat) -> Bool {
        guard case var .movingOn(move) = self, move.beat == beat else { return false }
        move.beat = next
        self = .movingOn(move)
        return true
    }

    // MARK: What the screen reads

    /// The sets logged and stored but not yet drawn: the screen draws the workout without them.
    public var hidden: [PlannedSet] {
        switch self {
        case let .loggingEarly(set), let .held(set): [set]
        case let .marking(marking): [marking.set]
        case let .movingOn(move) where move.beat == .logged: [move.set]
        case let .closing(set, false), let .fadingOn(set, false, _): [set]
        case let .resting(rest) where rest.beat == .logged: [rest.set]
        case let .ending(ending): ending.hidden.map { [$0] } ?? []
        case .idle, .starting, .running, .countingIn, .movingOn, .closing, .fadingOn,
             .resting: []
        }
    }

    /// Whether the workout moves on from a set logged: to another exercise, or past its last.
    public var isMovingOn: Bool {
        switch self {
        case .marking, .movingOn, .closing, .fadingOn: true
        // Until its close is over: the rows change height under it.
        // Between two sets of one, no row changes height.
        case let .resting(rest): !rest.isWithinExercise && rest.beat < .settled
        case .idle, .starting, .running, .loggingEarly, .countingIn, .held, .ending: false
        }
    }

    /// How the key is gone from its bar: as Start lands, with its room kept, until the workout's
    /// key comes up; as Start fades in with no motion, and from the key's leaving at the end to
    /// the end's rest, with its room. None while it shows. A rest's key is the screen's to take
    /// away: the bar swaps the key for Skip rest and +15 s (`WorkoutScreen.key(_:isOut:)`).
    public var keyGone: KeyGone? {
        switch self {
        case .starting(.landed): .keepingRoom
        case .starting(.fadingIn): .givingUpRoom
        case let .ending(ending) where ending.beat >= .keyLeaving: .givingUpRoom
        case .idle, .starting(.pressed), .starting(.growing), .running, .loggingEarly,
             .countingIn, .held, .marking, .movingOn, .closing, .fadingOn, .resting, .ending: nil
        }
    }
}
