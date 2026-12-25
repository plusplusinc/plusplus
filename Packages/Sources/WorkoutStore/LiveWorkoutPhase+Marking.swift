import Foundation

extension LiveWorkoutPhase {
    /// A set logged, drawn done on its row as the screen had it, and what its log leads to once
    /// the mark has been seen.
    public struct Marking: Equatable, Sendable {
        /// The set logged.
        public let set: PlannedSet
        let step: LiveWorkout.Step
        let rests: Bool
        let moves: Bool
    }

    /// The set logged drawn done on its row, which stays the current exercise, while the screen
    /// marks it: hidden from the rest of the workout as drawn (`hidden`) until what it leads to
    /// plays.
    public var marked: PlannedSet? {
        guard case let .marking(marking) = self else { return nil }
        return marking.set
    }

    /// What the set's log leads to, as a log with no mark would have entered it: from a mark,
    /// where `show()` goes on to it, as one change, the set going from drawn done on its row to
    /// shown in the step; else the phase itself. Entered as a step of its own, the screen drew
    /// it, the set hidden and its row on it again, and the row left's parts went out green.
    public var leadsTo: Self {
        guard case let .marking(marking) = self else { return self }
        var next = self
        next.enter(marking.set, leadingTo: marking.step, rests: marking.rests, moves: marking.moves)
        return next
    }

    /// What a log of `set` leading to `step` enters, as `log(_:leadingTo:rests:moves:marks:)`
    /// describes.
    mutating func enter(
        _ set: PlannedSet,
        leadingTo step: LiveWorkout.Step,
        rests: Bool,
        moves: Bool,
    ) {
        switch step {
        // A rest between sets runs with no motion too, its swap at once.
        case .nextSet where rests:
            self = .resting(Resting(
                set: set,
                isBack: false,
                isWithinExercise: true,
                beat: .logged,
            ))
        case .nextSet:
            self = .held(set)
        // With no motion too: the rest crossfades in and out.
        case let .nextExercise(_, way) where rests:
            self = .resting(Resting(
                set: set,
                isBack: way.isBack,
                isWithinExercise: false,
                beat: .logged,
            ))
        case let .nextExercise(_, way) where moves:
            self = .movingOn(Move(set: set, way: way, beat: .logged))
        case .last where moves:
            self = .closing(set, isShown: false)
        case .nextExercise, .last:
            self = .fadingOn(set, isShown: false)
        }
    }
}
