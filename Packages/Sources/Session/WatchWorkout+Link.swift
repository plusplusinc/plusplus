import Foundation
import Health
import OSLog
import WorkoutStore

/// What the Watch hears: its workout session's own changes, and the phone's messages over it or
/// queued.
extension WatchWorkout {
    func handle(_ event: MirrorEvent) {
        switch event {
        case .connected:
            isPhoneInReach = true
            hasSession = true
            sentHeartRate = nil // A phone app launched since has none.
            sendHeld()
        case let .received(data):
            isPhoneInReach = true
            hasSession = true
            receive(data)
        case .disconnected:
            isPhoneInReach = false
            resendHeld()
        case .ended, .takenOver:
            hasSession = false
            sessionStopped(byAnotherApp: event == .takenOver)
            endHeldSession() // Gone before its limit: what it held goes queued now.
        case let .paused(date):
            sessionChanged(to: .paused, at: date)
        case let .resumed(date):
            sessionChanged(to: .running, at: date)
        case let .pauseOrResumeRequested(date):
            pauseOrResume(askedAt: date)
        case let .heartRate(reading):
            take(reading)
            heartRates.append(reading)
        }
    }

    /// A message from the phone; `queued`, the second way, which may bring it hours late.
    func receive(_ data: Data, queued: Bool = false) {
        guard let message = LinkMessage.decoded(from: data) else {
            Logger.watch.error("A message from the phone did not read")
            return
        }
        switch message.body {
        case .hello where queued:
            phoneLaunched(asking: message.session, ask: message.ask)
        case .hello:
            send(.hello, session: message.session)
            if linked?.sessionID == message.session {
                sendHeld()
            }
        case let .state(state):
            take(state, for: message.session)
        case let .ended(end):
            // A queued end answers only what the wrist holds: a late copy never ends a Start.
            guard !queued || holds(message.session) else { return }
            take(end, for: message.session)
        case .actions, .heartRate, .heartRates, .neverHad:
            break
        }
    }
}
