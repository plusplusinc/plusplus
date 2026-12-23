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
        stop = byAnotherApp ? .anotherApp : stop ?? .unexplained
    }

    /// Continue, after the workout session stopped: begins one again, which ends another app's,
    /// and sends what the wrist holds once the phone hears it.
    public func continueHere() async {
        guard let stopped else { return }
        stop = nil
        do {
            try await mirror.begin()
        } catch {
            Logger.watch.error("The workout session did not begin again: \(error)")
            stop = stopped
            return
        }
        sendHeld()
        reschedule()
    }

    /// Leave, after the workout session stopped: the wrist stops following the workout and
    /// begins no workout session, so another app's goes on. What the phone has yet to confirm is
    /// held as an earlier workout's (`LinkedWorkout.leave()`), sent once a workout session links
    /// the two again; the phone's state for this workout, then, brings it back.
    public func leaveStopped() {
        guard stopped != nil, var linked else { return }
        stop = nil
        linked.leave()
        self.linked = linked.earlier.isEmpty ? nil : linked
        write(self.linked.flatMap { try? JSONEncoder().encode($0) })
        // No workout session to send them on: queued, so the phone, which may still run the
        // workout, has them now rather than at the next Start.
        queueHeld()
        reschedule()
    }
}
