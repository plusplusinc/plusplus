import Foundation
import WorkoutStore

/// What the wrist did stays held until a state from the phone confirms it
/// (`LinkedWorkout.take(_:for:)`), and goes out again on a timer until then: a send that
/// returns is no proof the phone applied it, as a phone app in the background takes it and does
/// nothing. A plan the phone's state names and the Watch lacks is asked for on the same timer.
extension WatchWorkout {
    /// How often the Watch sends again the actions the phone has not confirmed, while it holds
    /// any, and asks again for a plan it lacks.
    public static let resendInterval = 5.0

    /// The actions the phone has not confirmed, and the workout session they are for; nil with
    /// none, alone, or taken over, with no link to send them on.
    var held: (session: UUID, actions: [LinkAction])? {
        guard !isAlone, stopped == nil, let linked, let session = linked.sessionID,
              !linked.pending.isEmpty
        else { return nil }
        return (session, linked.pending)
    }

    /// What the wrist held for earlier workout sessions when the next one's state came
    /// (`LinkedWorkout.earlier`): each sent with `held` until the phone's end for it joins them.
    private var heldEarlier: [LinkedWorkout.Held] {
        guard !isAlone, stopped == nil else { return [] }
        return linked?.earlier ?? []
    }

    /// Whether the phone owes the Watch something: a confirmation, or a plan.
    private var isOwed: Bool {
        held != nil || !heldEarlier.isEmpty || planAsked != nil
    }

    /// Asks for a plan the Watch lacks, with a hello the phone answers with it, and sends the
    /// actions the phone has not confirmed; again each `resendInterval` until the phone's
    /// states, or its end for an earlier workout session, bring both
    /// (`LinkedWorkout.take(_:for:)`, `LinkedWorkout.endEarlier(_:for:)`). Only while a workout
    /// session runs to send on (`hasSession`): with none, they wait, and go as one begins.
    func sendHeld() {
        guard hasSession else { return }
        if let planAsked {
            send(.hello, session: planAsked)
        }
        for held in heldMessages {
            send(.actions(held.actions), session: held.session)
        }
        resendHeld()
    }

    /// Everything the wrist holds for the phone, oldest workout session first: `heldEarlier`,
    /// then `held`. Sent on the workout session (`sendHeld()`), or queued with none
    /// (`queueHeld()`).
    var heldMessages: [(session: UUID, actions: [LinkAction])] {
        heldEarlier.map { ($0.session, $0.actions) } + [held].compactMap(\.self)
    }

    /// While the phone owes the Watch something, sends again each `resendInterval`, in reach or
    /// not: the phone applies each action once (`PhoneLink`), so a resend it already has
    /// changes nothing.
    func resendHeld() {
        guard resending == nil, hasSession, isOwed else { return }
        let timer = timer
        resending = Task { [weak self] in
            while true {
                try? await timer.sleep(for: .seconds(Self.resendInterval))
                guard let self, hasSession, isOwed else { break }
                sendHeld()
            }
            self?.resending = nil
        }
    }

    func send(_ body: LinkMessage.Body, session: UUID) {
        guard !isAlone, let data = try? LinkMessage(session: session, body: body).encoded()
        else { return }
        let mirror = mirror
        Task { [weak self] in
            do {
                try await mirror.send(data)
                self?.isPhoneInReach = true
            } catch {
                self?.isPhoneInReach = false
                self?.resendHeld()
            }
        }
    }
}
