import Foundation
import WorkoutStore

extension LiveWorkout {
    /// The clock at which the count on screen reads 0:00 at `date`, and what the wrist plays
    /// then: a rest run out, or a "Start in" over. Either holds 0:00 a second
    /// (`LiveWorkout.restHold`, `startInHold`) before the screen moves on, and played at the
    /// move, the haptic came a second after the 0:00 it marks. Nil for a skipped rest, which
    /// never reads 0:00, and while paused.
    func countZero(at date: Date) -> (clock: Double, haptic: WatchHaptic)? {
        guard !workoutSession.isPaused else { return nil }
        return switch situation(at: date) {
        case let .resting(rest) where rest.skippedAt == nil: (rest.endClock, .restEnded)
        case let .countingIn(count): (count.startClock - Self.startInHold, .startInEnded)
        default: nil
        }
    }
}
