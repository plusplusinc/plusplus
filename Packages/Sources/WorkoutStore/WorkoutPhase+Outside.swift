import Foundation

extension WorkoutPhase {
    /// Whether `action`, from the other device, cuts what the screen plays, so the screen settles
    /// at once to what the store holds (`settleAtOnce(resuming:at:)`): every action but a count
    /// begun for the set a move is on its way to, which the move lands on as it would on one it
    /// began itself. The Watch begins a count due when the phone hasn't
    /// (`WatchWorkout.countGrace`),
    /// and settled at once, the move's motion was lost to a jump.
    public func isCut(by action: WorkoutAction, in live: LiveWorkout?) -> Bool {
        guard case let .beginCount(count) = action, let live else { return true }
        switch self {
        case let .movingOn(move):
            return live.hiding([move.set]).step(logging: move.set)
                != .nextExercise(to: count.set, way: move.way)
        default:
            return true
        }
    }
}
