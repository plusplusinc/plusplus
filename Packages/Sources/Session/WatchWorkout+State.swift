import Foundation
import WorkoutStore

/// The phone's state of the workout on the Watch: taken as the wrist's copy
/// (`LinkedWorkout.take(_:for:)`), never over what the wrist holds for the phone to join.
extension WatchWorkout {
    /// The workout as the wrist shows it now.
    public var live: LiveWorkout? {
        linked?.live
    }

    /// Keeps the phone's Health access as it is told, for the app's life.
    func followPhoneHealth() {
        let told = queue.health
        Task { [weak self] in
            for await access in told {
                self?.phoneHealth = access
            }
        }
    }

    /// The phone's `state` of workout session `session`.
    func take(_ state: LinkState, for session: UUID) {
        // A state sent before the end can arrive after it and bring the workout back, or drop
        // what the wrist holds for the phone to join.
        guard !endedSessions.contains(session),
              linked?.sessionID != session || linked?.ended == nil
        else { return }
        let before = live
        var linked = linked ?? LinkedWorkout()
        linked.take(state, for: session)
        // Its plan's state was lost or overtaken: asked for until it comes, but not for a
        // workout discarded here.
        planAsked = linked.lacksPlan && !linked.holdsDiscard ? session : nil
        self.linked = linked.live == nil && !linked.holdsDiscard && linked.earlier.isEmpty
            ? nil : linked
        if !linked.earlier.isEmpty {
            // Earlier workouts', which the phone has yet to join: sent until it does.
            sendHeld()
        }
        if let planAsked {
            send(.hello, session: planAsked)
            resendHeld()
        }
        if live != nil { // No plan leaves none and Start waiting; a held Discard stays.
            awaitedStart = nil
            if lastTaken != session {
                lastTaken = session
            }
        }
        if let before {
            // A pause or Continue on the phone reaches the workout session too.
            followPause(from: before)
        }
        // Ended by the phone's state, as its end is: what the wrist did that the state doesn't
        // confirm stays held, with the workout session, until the phone joins it.
        if let live, let phone = linked.base?.session.session, !phone.isInProgress {
            ended = LinkEnd(live.workoutSession, at: now())
            var over = linked
            over.end(LinkEnd(phone, at: now(), watchSeq: state.watchSeq))
            self.linked = over
            if over.pending.isEmpty {
                endedSessions.insert(session)
                letGo()
                Task { await endSession() }
            } else {
                sendHeld()
                holdSession()
            }
        }
        save()
        reschedule()
    }
}
