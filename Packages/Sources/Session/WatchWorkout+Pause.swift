import Foundation
import Health
import OSLog
import WorkoutStore

/// Where the Watch's workout session stands, or is asked to go: paused, or running.
enum SessionPause: String {
    case paused
    case running

    init(paused: Bool) {
        self = paused ? .paused : .running
    }
}

/// The workout session's pause and the workout's agree both ways: the app's Pause and Continue,
/// and the phone's, pause and run the session, so the system's workout card and its time agree
/// with the app; a pause or play outside the app, as on the card, pauses or continues the workout,
/// whether the system changes the session itself or asks the app to
/// (`pauseOrResume(askedAt:)`). Apple documents neither for the card.
extension WatchWorkout {
    /// Pauses the workout session, or runs it again, where the workout paused or went on since
    /// `before`.
    func followPause(from before: LiveWorkout) {
        guard !isAlone, let after = live?.workoutSession.isPaused,
              after != before.workoutSession.isPaused
        else { return }
        askSession(SessionPause(paused: after))
    }

    /// Continue began a new workout session, which runs: the last one's unanswered ask is over,
    /// and a workout paused before then pauses it.
    func pauseContinuedSession() {
        asked = nil
        if live?.workoutSession.isPaused == true {
            askSession(.paused)
        }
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
    func sessionChanged(to state: SessionPause, at date: Date) {
        if let asked {
            Logger.watch.notice("Session \(state.rawValue): the app asked for \(asked.rawValue)")
            if asked == state {
                self.asked = nil
            } else {
                askSession(asked)
            }
            return
        }
        changedOutsideAt = date
        guard let session = live?.workoutSession, session.isInProgress,
              SessionPause(paused: session.isPaused) != state
        else {
            Logger.watch.notice("Session \(state.rawValue): no workout here, or already so")
            return
        }
        Logger.watch.notice("Session \(state.rawValue): the workout follows")
        act(state == .paused ? .pause : .resume, followsSession: true, at: now())
    }

    /// A request this near a change of the session from outside the app is the same tap, by the
    /// system's own times for the two.
    static let sameTap = 1.0

    /// The system asks the app to pause the workout, or to go on, at `date`: whichever the workout
    /// isn't, as its own Pause and Continue do. Where the same tap changed the session too, that
    /// change is what the workout follows, before this or after, or one tap would pause it and
    /// then continue it.
    func pauseOrResume(askedAt date: Date) {
        if let changedOutsideAt, abs(date.timeIntervalSince(changedOutsideAt)) < Self.sameTap {
            Logger.watch.notice("Pause or resume asked: the session changed with it")
            return
        }
        guard let session = live?.workoutSession, session.isInProgress else {
            Logger.watch.notice("Pause or resume asked: no workout runs here")
            return
        }
        Logger.watch.notice("Pause or resume asked, paused now: \(session.isPaused)")
        act(session.isPaused ? .resume : .pause, followsSession: false, at: now())
    }
}
