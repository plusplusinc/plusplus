import Foundation

/// A relaunch of the Watch app: the workout session the system kept, and what the wrist held.
extension WatchWorkout {
    /// Asked at every launch, as nothing else tells the app that no session was kept, and when
    /// the system says it kept one (`handleActiveWorkoutRecovery()`), in case the launch asked
    /// too soon. One at a time: a second ask answered while the first still takes its session
    /// back finds none left to take, and would call the workout stopped.
    public func recover() async {
        let before = recovering
        let recovery = Task {
            await before?.value
            await takeBack()
        }
        recovering = recovery
        await recovery.value
    }

    /// A workout session the system kept through a relaunch is taken back with the
    /// workout saved, or ended with none, unless a Start the phone ran meanwhile now waits. A
    /// workout in progress saved with no session kept, as one another app's took over, has no
    /// link: the Watch says it stopped (`WatchStop.unexplained`), once the system has answered,
    /// unless a session runs by then, as a Start's that began meanwhile.
    private func takeBack() async {
        let before = stop
        // One that stopped as it was taken back, as another app's workout began, is gone again.
        let recovered = await mirror.recover() && stop == before
        if recovered {
            hasSession = true
            stop = nil // A first answer of none, then the session after all.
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
