import Foundation
import WorkoutStore

/// What the wrist did stays held until a state from the phone confirms it
/// (`LinkedWorkout.take(_:for:)`), and goes out again on a timer until then: a send that
/// returns is no proof the phone applied it, as a phone app in the background takes it and does
/// nothing.
extension WatchWorkout {
    /// How often the Watch sends again the actions the phone has not confirmed, while it holds
    /// any.
    public static let resendInterval = 5.0

    /// The actions the phone has not confirmed, and the workout session they are for; nil with
    /// none, or alone.
    var held: (session: UUID, actions: [LinkAction])? {
        guard !isAlone, let linked, let session = linked.sessionID, !linked.pending.isEmpty
        else { return nil }
        return (session, linked.pending)
    }

    /// Sends the actions the phone has not confirmed, and again each `resendInterval` until a
    /// state confirms them (`LinkedWorkout.take(_:for:)`).
    func sendHeld() {
        guard let held else { return }
        send(.actions(held.actions), session: held.session)
        resendHeld()
    }

    /// While actions are held, sends them again each `resendInterval`, in reach or not: the
    /// phone applies each once (`PhoneLink`), so a resend it already has changes nothing.
    func resendHeld() {
        guard resending == nil, held != nil else { return }
        let timer = timer
        resending = Task { [weak self] in
            while true {
                try? await timer.sleep(for: .seconds(Self.resendInterval))
                guard let self, held != nil else { break }
                sendHeld()
            }
            self?.resending = nil
        }
    }
}
