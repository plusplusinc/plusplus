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
        guard !endedSessions.contains(session) || session == LinkMessage.noWorkout
        else { return }
        if var kept = linked, kept.earlier.contains(where: { $0.session == session }) {
            // An earlier workout's, held past the next one's state: dropped as it says joined.
            kept.endEarlier(end, for: session)
            if kept.sessionID == nil, kept.earlier.isEmpty {
                // All it held, as after Close: nothing is left, and a later copy changes nothing.
                endedSessions.insert(session)
                linked = nil
                save()
            } else if kept != linked {
                linked = kept
                save()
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
        let showsEnd = linked?.ended == nil && dismissedUnheard != session || ended != nil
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
            linked = kept
        }
        // One held from before a waiting Start is over on the phone: the Start's session goes on.
        let startGoesOn = awaitedStart != nil && session == held
        if !startGoesOn {
            awaitedStart = nil
            showPage(of: end, shows: showsEnd, isHeld: session == held)
        }
        endedSessions.insert(session)
        letGo()
        clock?.cancel()
        guard !startGoesOn else { return }
        Task { await wrapUp(end, of: session) }
    }

    /// Sends a finished workout's heart rate, then ends its workout session.
    private func wrapUp(_ end: LinkEnd, of session: UUID) async {
        if end.finished {
            await sendHeartRates(of: session)
        }
        // A Start while that was sent has a workout session of its own.
        guard awaitedStart == nil, !isInProgress else { return }
        await endSession()
    }

    /// Sends the phone what the wrist read of workout session `id`, once, both ways: over the
    /// workout session, there within the second, and queued, for a phone out of its reach. The
    /// phone asks by it to attach heart rate in Apple Health, and taking it twice changes nothing.
    /// Returns once the first way is through, or after `heartRatesLimit`: with the phone out of
    /// reach that send may never return, and the sensor stays on until the session ends.
    private func sendHeartRates(of id: UUID) async {
        guard let rates = LinkHeartRates(heartRates),
              let data = try? LinkMessage(session: id, body: .heartRates(rates)).encoded()
        else { return }
        heartRates = []
        queue.send(data)
        let (over, end) = AsyncStream.makeStream(of: Void.self)
        let (mirror, timer) = (mirror, timer)
        let sending = Task {
            try? await mirror.send(data)
            end.finish()
        }
        let limit = Task {
            try? await timer.sleep(for: .seconds(Self.heartRatesLimit))
            end.finish()
        }
        for await _ in over { }
        sending.cancel()
        limit.cancel()
    }

    /// How long the workout session waits, once over, for its heart rate to go to the phone.
    static let heartRatesLimit = 3.0

    /// The finished page for `end`. Finished on the wrist, then discarded on the phone, the
    /// workout held is kept nowhere, so its page goes.
    private func showPage(of end: LinkEnd, shows: Bool, isHeld: Bool) {
        if end.finished, shows {
            ended = end
        } else if !end.finished, isHeld {
            ended = nil
        }
    }

    /// The workout is over with nothing of it left to send: only what earlier ones' still hold
    /// for the phone stays (`LinkedWorkout.earlier`).
    func letGo() {
        linked?.leave()
        if linked?.earlier.isEmpty != false {
            linked = nil
        }
        save()
    }

    /// Writes the wrist's copy, for a relaunch to come back to; nil with none.
    func save() {
        write(linked.flatMap { try? JSONEncoder().encode($0) })
    }

    /// Holds `kept`, a workout over on the phone with actions it has yet to apply, and sends
    /// them again; shows `end` on the finished page, where given.
    private func keep(_ kept: LinkedWorkout, showing end: LinkEnd?) {
        linked = kept
        if let end {
            ended = end
        }
        save()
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

    /// Ends the workout session once the workout is over on the wrist or the phone:
    /// `wristEndLimit` from now while the phone has yet to end it, `heldSessionLimit` once it
    /// has. A hold already counting goes on, unless this one is the shorter.
    func holdSession() {
        let limit = linked?.ended == nil ? Self.wristEndLimit : Self.heldSessionLimit
        if let holding {
            guard limit < holding.limit else { return }
            holding.task.cancel()
        }
        let timer = timer
        holding = (limit, Task { [weak self] in
            try? await timer.sleep(for: .seconds(limit))
            guard !Task.isCancelled else { return }
            self?.endHeldSession()
        })
    }

    /// Ends the workout session held for actions the phone has yet to hear or join, keeping
    /// them; with none held, or a Start waiting for its own session, nothing.
    func endHeldSession() {
        guard holding != nil else { return }
        holding?.task.cancel()
        holding = nil
        guard awaitedStart == nil, linked != nil, !isInProgress else { return }
        Task { await endSession() }
    }

    /// The finished page's Done: back to idle, ending a workout session held for actions the
    /// phone has yet to join (`endHeldSession()`).
    public func dismissEnded() {
        ended = nil
        dismissedUnheard = linked?.ended == nil ? linked?.sessionID : nil
        endHeldSession()
    }

    /// Whether a workout runs on the wrist, as against none, or one over there or on the phone.
    var isInProgress: Bool {
        live?.workoutSession.isInProgress == true
    }

    /// Queues what the wrist holds (`heldMessages`) the second way to the phone (`WatchQueue`),
    /// for when no workout session links the two: the phone applies each action once, whichever
    /// way it comes first, and its end comes back the same way.
    func queueHeld() {
        for held in heldMessages {
            guard let data = try? LinkMessage(session: held.session, body: .actions(held.actions))
                .encoded()
            else { continue }
            queue.send(data)
        }
    }

    /// Whether the wrist holds workout session `id`, as its own or an earlier one.
    func holds(_ id: UUID) -> Bool {
        linked?.sessionID == id || linked?.earlier.contains { $0.session == id } == true
    }
}
