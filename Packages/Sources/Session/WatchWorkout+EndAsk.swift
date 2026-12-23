import Foundation
import WorkoutStore

/// End's choice on the wrist (`EndAsk`): the workout waits, paused, for its answer, on the phone
/// too, which hears the pause.
extension WatchWorkout {
    /// End was tapped: pauses the workout, unless it is paused already. Nothing more asked again
    /// while the first ask holds it.
    public func askToEnd() {
        guard endAsk?.holds(live?.workoutSession) != true else { return }
        let date = now()
        endAsk = EndAsk(on: live?.workoutSession, at: date)
        if endAsk?.pauses == true {
            act(.pause, followsSession: false, at: date)
        }
    }

    /// The choice was put away with the workout not ended: it runs on, where the ask paused it.
    public func keepGoing() {
        if endAsk?.holds(live?.workoutSession) == true {
            tap(.resume)
        }
        endAsk = nil
    }
}
