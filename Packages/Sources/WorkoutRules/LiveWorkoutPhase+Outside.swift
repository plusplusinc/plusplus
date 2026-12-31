import Foundation

extension LiveWorkoutPhase {
    /// Whether `action`, from the other device, cuts what the screen plays, so the screen settles
    /// at once to what the store holds (`settleAtOnce(resuming:at:)`): every action but a count
    /// begun for the set a move is on its way to, which the move lands on as it would on a count
    /// the screen began itself. A set marked done ahead of its move is judged as the move it
    /// leads to: the mark holds, and the move plays.
    public func isCut(by action: LiveWorkoutAction, in live: LiveWorkout?) -> Bool {
        guard case let .beginCount(count) = action, let live else { return true }
        switch leadsTo {
        case let .movingOn(move):
            return live.step(logging: move.set) != .nextExercise(to: count.set, way: move.way)
        case let .leavingRest(leaving) where leaving.beat != nil:
            return live.step(logging: leaving.set)
                != .nextExercise(to: count.set, way: leaving.way)
        default:
            return true
        }
    }
}
