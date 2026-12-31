import Foundation

extension LiveWorkoutPhase {
    /// A rest between exercises over, and the way from it to the next one (`endRest(moves:)`):
    /// the set logged was drawn done as the rest came in, so nothing of it is left to show, and
    /// the key comes back with the next set's words.
    public struct LeavingRest: Equatable, Sendable {
        /// The set the rest followed.
        public let set: PlannedSet
        /// Whether the next exercise is above, back up a superset's loop. Its next round shows
        /// from the start, its words arriving with its segments and figures: held on the round
        /// just done, the caption read "Round 1 of 3" over the next round's green segment for
        /// half a second. So its `way` is never back into a later round, which holds one.
        public let isBack: Bool
        public internal(set) var motion: Motion

        public enum Motion: Equatable, Sendable {
            /// The pulse sets off from the rest's word, on a move's beats from `shown`.
            case moving(Move.Beat)
            /// With no motion, one fade.
            case fading
        }

        /// The way a move from the rest goes.
        var way: MoveWay {
            isBack ? .back : .onward
        }

        /// The beat of the move from the rest; nil in a fade.
        public var beat: Move.Beat? {
            guard case let .moving(beat) = motion else { return nil }
            return beat
        }
    }

    /// The way out of a rest between exercises, while it plays.
    public var leavingRest: LeavingRest? {
        guard case let .leavingRest(leaving) = self else { return nil }
        return leaving
    }

    /// Whether a pulse is on its way to the next exercise's node, from a log or from a rest: no
    /// node is lit until it lands.
    public var isPulseOnItsWay: Bool {
        (move?.isLanded ?? leavingRest?.beat.map { $0 >= .landed }) == false
    }

    /// Coming back to a set out of a rest, whose end began the set's count: within one exercise
    /// as it swaps back, or on the way from the rest's word. A set then is in its "Start in" or,
    /// timed with none due, already counts.
    public var isLeavingRest: Bool {
        leavingRest != nil || resting?.beat == .returning
    }
}
