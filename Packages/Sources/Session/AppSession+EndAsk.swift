import Foundation
import WorkoutStore

/// End's dialog on the phone (`EndAsk`): the workout waits, paused, for its answer.
extension AppSession {
    /// End was tapped: pauses the workout, unless it is paused already. Nothing with none in
    /// progress, or asked again while the first ask holds it.
    public func askToEnd(at now: Date = .now) {
        guard endAsk?.holds(workoutSession) != true else { return }
        endAsk = EndAsk(on: workoutSession, at: now)
        if endAsk?.pauses == true {
            send(.did(.pause), at: now)
        }
    }

    /// The dialog went with the workout not ended: it runs on, where the ask paused it, and one
    /// left open meanwhile, or asked about for that, is kept going with (`keepOpen(at:)`).
    /// Nothing once Finish or Discard has ended it.
    public func keepGoing(at now: Date = .now) {
        if endAsk?.holds(workoutSession) == true {
            send(.did(.resume), at: now)
        }
        endAsk = nil
        keepOpen(at: now)
    }

    /// When a Finish tapped at `now` ends the workout: at End's tap, from its dialog.
    public func finishDate(at now: Date = .now) -> Date {
        endAsk?.finish(of: workoutSession, at: now) ?? now
    }
}
