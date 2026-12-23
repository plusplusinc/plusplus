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
        if let linked {
            sendHeld()
            reschedule()
            let isOver = live?.workoutSession.isInProgress != true
            if recovered, isOver {
                holdSession(for: linked.ended == nil ? Self.wristEndLimit : Self.heldSessionLimit)
            } else if !hasSession, isOver {
                // Queued again: the copy queued as the session ended may have gone to a phone
                // app that quit before applying it, and the phone applies each action once.
                queueHeld()
            }
        } else if recovered, awaitedStart == nil {
            await endSession()
        }
    }
}
