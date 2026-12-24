import Foundation

extension WorkoutPhase {
    /// A set just logged and stored, as far as the screen has drawn it.
    struct Logged {
        let set: PlannedSet
        let stage: Stage
        /// Whether a rest has come between its log and the move or fade playing now.
        var isFromRest = false

        /// In order.
        enum Stage: Comparable {
            /// Stored, not yet drawn.
            case stored
            /// Drawn, its row where it stood.
            case drawn
            /// Drawn, its row closing or fading as it shows.
            case closing
            /// A move's rows shifting, the row left shrinking.
            case leaving
        }
    }

    /// The set just logged, until the screen is past it: a move's next row rolled on, or its rest
    /// drawn. Its readers each take the part they need. Nil once ending, which keeps its own
    /// (`endingHidden`).
    var logged: Logged? {
        switch self {
        case let .loggingEarly(set), let .held(set):
            Logged(set: set, stage: .stored)
        case let .marking(marking):
            Logged(set: marking.set, stage: .stored)
        case let .movingOn(move):
            Self.stage(of: move.beat).map {
                Logged(set: move.set, stage: $0, isFromRest: move.isFromRest)
            }
        case let .closing(set, isShown):
            Logged(set: set, stage: isShown ? .closing : .stored)
        case let .fadingOn(set, isShown, isFromRest):
            Logged(set: set, stage: isShown ? .closing : .stored, isFromRest: isFromRest)
        case let .resting(rest):
            rest.beat == .logged ? Logged(set: rest.set, stage: .stored) : nil
        case .idle, .starting, .running, .countingIn, .ending:
            nil
        }
    }

    private static func stage(of beat: Move.Beat) -> Logged.Stage? {
        switch beat {
        case .logged: .stored
        case .shown, .landed: .drawn
        case .shifting: .leaving
        case .rolled: nil
        }
    }

    /// The sets logged and stored but not yet drawn: the screen draws the workout without them.
    public var hidden: [PlannedSet] {
        let set = logged.flatMap { $0.stage == .stored ? $0.set : nil } ?? endingHidden
        return set.map { [$0] } ?? []
    }

    /// The set an End now hides (`end(_:at:)`).
    var hiddenByEnd: PlannedSet? {
        logged.flatMap { $0.stage <= .drawn ? $0.set : nil }
    }

    /// The set logged and not yet drawn when End came, which it keeps hidden.
    public var endingHidden: PlannedSet? {
        guard case let .ending(ending) = self else { return nil }
        return ending.hidden
    }

    /// The set just logged, still drawn: its "Log early" key filling, held, moving on until the
    /// rows shift, closing, fading on, or before its rest shows. A timed one keeps its count
    /// where the log stopped it.
    public var loggedAndDrawn: PlannedSet? {
        logged.flatMap { $0.stage <= .closing && !$0.isFromRest ? $0.set : nil }
    }

    /// The set whose words the key keeps while the workout moves on from it: a move's until the
    /// next row rolls on, a close's and a fade's until they are over, so the key changes with the
    /// row, not before it. Not into a rest, whose keys take its place.
    public var keySet: PlannedSet? {
        guard isMovingOn, resting == nil else { return nil }
        return logged.flatMap { $0.isFromRest ? nil : $0.set }
    }
}
