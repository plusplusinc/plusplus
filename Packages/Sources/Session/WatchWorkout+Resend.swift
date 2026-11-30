import Foundation
import Health
import OSLog
import WorkoutStore

/// What the wrist did stays held until a state from the phone confirms it
/// (`LinkedWorkout.take(_:for:)`), and goes out again on a timer until then: a send that
/// returns is no proof the phone applied it, as a phone app in the background, or ended by the
/// system, takes it and does nothing.
extension WatchWorkout {
    /// How often the Watch sends again the actions the phone has not confirmed, while it holds
    /// any.
    public static let resendInterval = 5.0
    /// How long held actions go unconfirmed before the Watch hands its workout session to the
    /// phone again, which brings up a phone app the system ended; each hand-over that brings
    /// no confirmation doubles the wait, up to `remirrorAfterMost`.
    public static let remirrorAfter = 30.0
    public static let remirrorAfterMost = 240.0

    /// The actions the phone has not confirmed, and the workout session they are for; nil with
    /// none, or alone.
    var held: (session: UUID, actions: [LinkAction])? {
        guard !isAlone, let linked, let session = linked.sessionID, !linked.pending.isEmpty
        else { return nil }
        return (session, linked.pending)
    }

    /// While actions are held, sends them again each `resendInterval`, in reach or not: the
    /// phone applies each once (`PhoneLink`), so a resend it already has changes nothing. Once
    /// they have gone unconfirmed for `remirrorWait`, hands the workout session to the phone
    /// again (`WorkoutMirror.remirror`), whether its sends return or throw, as nothing
    /// reconnects a phone app the system ended.
    func resendHeld() {
        guard resending == nil, held != nil else { return }
        let timer = timer
        resending = Task { [weak self] in
            while true {
                try? await timer.sleep(for: .seconds(Self.resendInterval))
                guard let self, held != nil else { break }
                unconfirmed += Self.resendInterval
                if unconfirmed >= remirrorWait {
                    unconfirmed = 0
                    remirrorWait = min(remirrorWait * 2, Self.remirrorAfterMost)
                    Logger.watch.info("Held actions unconfirmed; mirroring to the phone again")
                    await mirror.remirror()
                }
                sendHeld()
            }
            self?.resending = nil
        }
    }

    /// A state from the phone confirmed held actions: the link works, and the waits start over.
    func phoneConfirmed() {
        unconfirmed = 0
        remirrorWait = Self.remirrorAfter
    }
}
