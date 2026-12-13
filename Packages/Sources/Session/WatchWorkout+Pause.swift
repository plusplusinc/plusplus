import Health
import WorkoutStore

/// Where the Watch's workout session stands, or is asked to go: paused, or running.
enum SessionPause: Equatable {
    case paused
    case running

    init(paused: Bool) {
        self = paused ? .paused : .running
    }
}

/// The workout session's pause and the workout's agree both ways: the app's Pause and Continue,
/// and the phone's, pause and run the session, so the system's workout card and its time agree
/// with the app; a pause or play on the card, outside the app, pauses or continues the workout.
extension WatchWorkout {
    /// Pauses the workout session, or runs it again, where the workout paused or went on since
    /// `before`.
    func followPause(from before: LiveWorkout) {
        guard !isAlone, let after = live?.workoutSession.isPaused,
              after != before.workoutSession.isPaused
        else { return }
        askSession(SessionPause(paused: after))
    }

    /// Asks the workout session to pause or run, and waits for its report of it: until then a
    /// report of the other state is the late echo of an earlier ask.
    private func askSession(_ wanted: SessionPause) {
        asked = wanted
        let mirror = mirror
        Task { [weak self] in
            let changes = wanted == .paused ? await mirror.pause() : await mirror.resume()
            if !changes, self?.asked == wanted {
                self?.asked = nil
            }
        }
    }

    /// The workout session paused or ran again. From outside the app, as the Smart Stack's
    /// workout card does, the workout does the same, as Pause and Continue do, and the phone
    /// hears it. The report of the app's own ask changes nothing; one of an earlier ask, come
    /// after a newer one, sends the newer again, as the session may have skipped it while it
    /// was still changing.
    func sessionChanged(to state: SessionPause) {
        if let asked {
            if asked == state {
                self.asked = nil
            } else {
                askSession(asked)
            }
            return
        }
        guard let session = live?.workoutSession, session.isInProgress,
              SessionPause(paused: session.isPaused) != state
        else { return }
        act(state == .paused ? .pause : .resume, followsSession: true)
    }
}
