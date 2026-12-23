import Foundation

/// A relaunch of the Watch app: the workout session the system kept, and what the wrist held.
extension WatchWorkout {
    /// At launch: a workout session the system kept through a relaunch is taken back with the
    /// workout saved, or ended with none, unless a Start the phone ran meanwhile now waits. A
    /// workout in progress saved with no session kept, as one another app's took over, has no
    /// link: the Watch says it stopped (`WatchStop.unexplained`), once the system has answered,
    /// unless a session runs by then, as a Start's that began meanwhile.
    public func recover() async {
        let recovered = await mirror.recover()
        if recovered {
            hasSession = true
        } else if !hasSession, awaitedStart == nil {
            sessionStopped(byAnotherApp: false)
        }
        if linked != nil {
            sendHeld()
            reschedule()
            if recovered, !isInProgress {
                holdSession()
            }
            if !hasSession {
                // No session to send on, as when the app quit after a Finish out of reach.
                queueHeld()
            }
        } else if recovered, awaitedStart == nil {
            await endSession()
        }
    }
}
