import Foundation

extension WorkoutPhase {
    /// Whether `action`, from the other device, cuts what the screen plays, so the screen settles
    /// at once to what the store holds (`settleAtOnce(resuming:at:)`): every action but a count
    /// begun for the set a move is on its way to, which the move lands on as it would on a count
    /// the screen began itself. A set marked done ahead of its move is judged as the move it
    /// leads to: the mark holds, and the move plays.
    public func isCut(by action: WorkoutAction, in live: LiveWorkout?) -> Bool {
        guard case let .beginCount(count) = action, case let .movingOn(move) = leadsTo, let live
        else { return true }
        return live.step(logging: move.set) != .nextExercise(to: count.set, way: move.way)
    }
}
