import Foundation
import WorkoutStore

/// The phone's end of a workout on the Watch. What the wrist did before the phone's Finish and
/// the phone has not applied stays held, and goes again, until the phone's end says it has
/// joined the workout (`LinkEnd.watchSeq`); the workout session, which the link runs on, stays
/// with it. A Discard keeps nothing.
extension WatchWorkout {
    /// The phone's end of `session`, sent three times: a later copy would end the next Start's
    /// session or bring back the finished page. `LinkMessage.noWorkout`'s is the same each time.
    func take(_ end: LinkEnd, for session: UUID) {
        guard session != endedSession || session == LinkMessage.noWorkout else { return }
        if var kept = linked, kept.earlier.contains(where: { $0.session == session }) {
            // An earlier workout's, held past the next one's state: dropped as it says joined.
            kept.endEarlier(end, for: session)
            if kept != linked {
                linked = kept
                write(try? JSONEncoder().encode(kept))
            }
            return
        }
        let held = linked?.sessionID
        if let held, held != session {
            // Another workout's end: a phone that ended this one out of reach could not say so,
            // and answers this hello with this one's end, or its state.
            send(.hello, session: held)
            return
        }
        // With no workout, only a Start still waiting has a workout session to end.
        guard linked != nil || awaitedStart != nil else { return }
        // A finished page left with Done stays gone as later ends come.
        let showsEnd = linked?.ended == nil || ended != nil
        if var kept = linked {
            kept.end(end)
            if !kept.pending.isEmpty {
                // Each copy of the same end, and the phone's answer to each resend, changes
                // nothing more: the resend timer sends again, not each answer.
                if kept != linked {
                    keep(kept, showing: showsEnd && awaitedStart == nil ? end : nil)
                }
                return
            }
        }
        // One held from before a waiting Start is over on the phone: the Start's session goes on.
        let startGoesOn = awaitedStart != nil && session == held
        if !startGoesOn {
            awaitedStart = nil
            ended = end.finished && showsEnd ? end : ended
        }
        endedSession = session
        linked = nil
        write(nil)
        clock?.cancel()
        guard !startGoesOn else { return }
        stopHolding()
        Task { await mirror.end() }
    }

    /// Holds `kept`, a workout over on the phone with actions it has yet to apply, and sends
    /// them again; shows `end` on the finished page, where given.
    private func keep(_ kept: LinkedWorkout, showing end: LinkEnd?) {
        linked = kept
        if let end {
            ended = end
        }
        write(try? JSONEncoder().encode(kept))
        clock?.cancel()
        sendHeld()
        holdSession()
    }

    /// How long the workout session, and its sensors with it, stays on after the phone's end
    /// for actions the phone has yet to join, unless Done ends it sooner: enough for a few
    /// resends.
    public static let heldSessionLimit = 60.0
    /// How long it stays on after a Finish or a Discard on the wrist that the phone has yet to
    /// hear, unless Done or the phone's end ends it sooner: enough to walk back to the phone.
    public static let wristEndLimit = 180.0

    /// Ends the workout session `limit` from now, once the workout is over on the wrist or the
    /// phone; a hold already counting goes on, unless `limit` is the shorter.
    func holdSession(for limit: Double = heldSessionLimit) {
        if holding != nil {
            guard let holdingLimit, limit < holdingLimit else { return }
            holding?.cancel()
        }
        holdingLimit = limit
        let timer = timer
        holding = Task { [weak self] in
            try? await timer.sleep(for: .seconds(limit))
            guard !Task.isCancelled else { return }
            self?.endHeldSession()
        }
    }

    /// Stops counting, as the workout session ended or a Start took it on.
    func stopHolding() {
        holding?.cancel()
        holding = nil
        holdingLimit = nil
    }

    /// Ends the workout session held for actions the phone has yet to hear or join, keeping
    /// them and queuing them (`queueHeld()`); with none held, or a Start waiting for its own
    /// session, nothing.
    func endHeldSession() {
        guard holding != nil else { return }
        stopHolding()
        guard awaitedStart == nil, linked != nil, live?.workoutSession.isInProgress != true
        else { return }
        queueHeld()
        Task { await mirror.end() }
    }

    /// Queues what the wrist holds, as `sendHeld()` sends it, the second way to the phone
    /// (`WatchQueue`), for when no workout session links the two: the phone applies each once,
    /// whichever way it comes first, and its end comes back the same way.
    func queueHeld() {
        guard !isAlone else { return }
        for earlier in linked?.earlier ?? [] {
            enqueue(.actions(earlier.actions), session: earlier.session)
        }
        if let held {
            enqueue(.actions(held.actions), session: held.session)
        }
    }

    private func enqueue(_ body: LinkMessage.Body, session: UUID) {
        guard let data = try? LinkMessage(session: session, body: body).encoded() else { return }
        queue.send(data)
    }
}
