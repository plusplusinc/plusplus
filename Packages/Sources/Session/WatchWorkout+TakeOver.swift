import Foundation
import OSLog
import WorkoutStore

/// Why the Watch's workout session stopped while the workout still ran, which the app did not
/// ask for: the wrist says so, and takes no set until Continue (`WatchWorkout.continueHere()`).
public enum WatchStop: Equatable, Sendable {
    /// Another app's workout began, which ends ours (`MirrorEvent.takenOver`).
    case anotherApp
    /// It ended with no reason given.
    case unexplained
}

/// Another app's workout on the Watch ends ours there, and the link to the phone with it: the
/// wrist says so and takes no set, which would have no way to the phone, until Continue, which
/// ends the other app's.
extension WatchWorkout {
    /// The workout session ended, or, `byAnotherApp`, another app's began, with the workout still
    /// running here. The app ends its own only once the workout is over here, or with none, so
    /// an end then is never its own; and the session a new one replaces reports nothing
    /// (`MirrorRelay`).
    func sessionStopped(byAnotherApp: Bool) {
        guard !isAlone, live?.workoutSession.isInProgress == true else { return }
        // The two can come in either order: another app's, once heard, is the reason.
        stopped = byAnotherApp ? .anotherApp : stopped ?? .unexplained
    }

    /// Continue, after the workout session stopped: begins one again, which ends another app's,
    /// and sends what the wrist holds once the phone hears it.
    public func continueHere() async {
        guard let stop = stopped else { return }
        stopped = nil
        do {
            try await mirror.begin()
        } catch {
            Logger.watch.error("The workout session did not begin again: \(error)")
            stopped = stop
            return
        }
        sendHeld()
        reschedule()
    }
}
