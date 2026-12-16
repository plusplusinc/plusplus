import Foundation
import WorkoutStore

/// A set's "Start in" and a timed set's count: each an event sent (`send(_:at:)`).
extension AppSession {
    /// Begins the current set's count, when it has none and one is due: as a rest before it
    /// ends, or as the screen lands on it.
    public func beginCount(at now: Date = .now) {
        send(.arrived, at: now)
    }

    /// Start has landed on the first set: its "Start in" begins now, and the workout's time
    /// starts as it ends (`LiveWorkout.landingStart(at:)`).
    public func landOnFirstSet(at now: Date = .now) {
        send(.startLanded, at: now)
    }

    /// Adds `seconds` to the timed set counting, unless it is over.
    public func extendCount(by seconds: Int, at now: Date = .now) {
        send(.did(.extendCount(by: seconds)), at: now)
    }

    /// Logs a count that ran out while the app was away, then begins the next set's count, as a
    /// screen opening on it does: the two events' result stored as one change, so nothing that
    /// follows the store (the Watch, the Live Activity) hears the log without the count.
    public func catchUp(at now: Date = .now) {
        guard let workoutSession,
              let caught = live?.handling(.timePassed, at: now)?.handling(.arrived, at: now)?
                  .workoutSession,
              caught != workoutSession
        else { return }
        change(.save(caught))
    }
}
