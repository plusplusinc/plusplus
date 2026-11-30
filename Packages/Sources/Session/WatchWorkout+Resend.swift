import Health
import OSLog
import WorkoutStore

/// What the wrist did stays held until a state from the phone confirms it
/// (`LinkedWorkout.take(_:for:)`), and goes out again on a timer until then: a send that
/// returns is no proof the phone applied it, as a phone app in the background, or ended by the
/// system, takes it and does nothing.
extension WatchWorkout {
    /// While actions are held, sends them again each `resendInterval`, in reach or not: the
    /// phone applies each once (`PhoneLink`), so a resend it already has changes nothing. Once
    /// resends that went out have gone unanswered for `remirrorAfter`, hands the workout
    /// session to the phone again (`WorkoutMirror.remirror`). Out of reach, the system
    /// reconnects by itself.
    func resendHeld() {
        guard resending == nil, hasHeld else { return }
        let timer = timer
        resending = Task { [weak self] in
            while !Task.isCancelled {
                try? await timer.sleep(for: .seconds(Self.resendInterval))
                guard let self, hasHeld else { break }
                if isPhoneInReach {
                    unanswered += 1
                }
                if Double(unanswered) * Self.resendInterval >= Self.remirrorAfter {
                    unanswered = 0
                    Logger.watch.info("Held actions unanswered; mirroring to the phone again")
                    await mirror.remirror()
                }
                guard let linked, let session = linked.sessionID else { break }
                send(.actions(linked.pending), session: session)
            }
            self?.resending = nil
        }
    }

    private var hasHeld: Bool {
        !isAlone && linked?.sessionID != nil && linked?.pending.isEmpty == false
    }
}
