import Foundation

/// A relaunch of either app: on the Watch, the workout session the system kept, and what the wrist
/// held; on the phone, the workout running here, handed to it again.
extension WatchWorkout {
    /// Asked at every launch, as nothing else tells the app that no session was kept, and when
    /// the system says it kept one (`handleActiveWorkoutRecovery()`), in case the launch asked
    /// too soon. One at a time: a second ask answered while the first still takes its session
    /// back finds none left to take, and would call the workout stopped.
    public func recover() async {
        await inTurn { await self.takeBack() }.value
    }

    /// Runs `step` once the last one given has run.
    @discardableResult
    private func inTurn(_ step: @escaping () async -> Void) -> Task<Void, Never> {
        let before = recovering
        let task = Task {
            await before?.value
            await step()
        }
        recovering = task
        return task
    }

    /// The phone's app launched with workout session `id` running, which its queued hello says
    /// (`PhoneLink.askQueued(about:)`): what the wrist holds goes back, and the workout session is
    /// mirrored to it again, as the launch before took the mirrored one with it. In turn with a
    /// recovery, as the hello may be what launched the Watch's app, and with another hello's.
    func phoneLaunched(asking id: UUID) {
        guard holds(id) else { return }
        queueHeld()
        inTurn {
            guard self.hasSession, self.linked?.sessionID == id else { return }
            await self.mirror.mirrorAgain()
        }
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
            sessionWaits = true // Kept from "Start in", perhaps; one running already runs on.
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
