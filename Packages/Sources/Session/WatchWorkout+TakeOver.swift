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
            // It may have got as far as running, sensors on; a Start's meanwhile is its own.
            if awaitedStart == nil {
                await mirror.end()
            }
            return
        }
        hasSession = true
        pauseContinuedSession()
        if stop == .unexplained {
            stop = nil // Set meanwhile by a recovery that found no session but this one.
        }
        sendHeld()
        reschedule()
    }

    /// Leave, after the workout session stopped: the wrist stops following the workout and
    /// begins no workout session, so another app's goes on. What the phone has yet to confirm is
    /// held as an earlier workout's (`LinkedWorkout.leave()`), and queued the second way, as
    /// nothing begins a session for this workout: the phone joins them to it as it runs, or once
    /// it has finished, whenever they arrive; or they go on the next Start's session, if first.
    public func leaveStopped() {
        guard stopped != nil, var linked else { return }
        stop = nil
        linked.leave()
        self.linked = linked.earlier.isEmpty ? nil : linked
        write(self.linked.flatMap { try? JSONEncoder().encode($0) })
        queueHeld()
        reschedule()
    }
}
