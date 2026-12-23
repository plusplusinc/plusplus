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
        guard !isAlone, !isTakenOver, let linked, let session = linked.sessionID,
              !linked.pending.isEmpty
        else { return nil }
        return (session, linked.pending)
    }

    /// Whether the phone owes the Watch something: a confirmation, or a plan.
    private var isOwed: Bool {
        held != nil || planAsked != nil
    }

    /// Asks for a plan the Watch lacks, with a hello the phone answers with it, and sends the
    /// actions the phone has not confirmed; again each `resendInterval` until the phone's
    /// states bring both (`LinkedWorkout.take(_:for:)`).
    func sendHeld() {
        if let planAsked {
            send(.hello, session: planAsked)
        }
        if let held {
            send(.actions(held.actions), session: held.session)
        }
        resendHeld()
    }

    /// While the phone owes the Watch something, sends again each `resendInterval`, in reach or
    /// not: the phone applies each action once (`PhoneLink`), so a resend it already has
    /// changes nothing.
    func resendHeld() {
        guard resending == nil, isOwed else { return }
        let timer = timer
        resending = Task { [weak self] in
            while true {
                try? await timer.sleep(for: .seconds(Self.resendInterval))
                guard let self, isOwed else { break }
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
