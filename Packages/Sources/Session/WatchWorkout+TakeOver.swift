import Foundation
import OSLog
import WorkoutStore

/// Another app's workout on the Watch ends ours there, and the link to the phone with it
/// (`HKError.Code.errorAnotherWorkoutSessionStarted`): the wrist says so and takes no set,
/// which would have no way to the phone, until Continue, which ends the other app's.
extension WatchWorkout {
    /// The workout session ended with the workout still running here: another app's took over.
    /// Ours end only once the workout has ended, or with none, so an end reported then is ours.
    func sessionEnded() {
        guard !isAlone, live?.workoutSession.isInProgress == true else { return }
        isTakenOver = true
    }

    /// Continue, after another app's workout took over: begins a workout session again, which
    /// ends the other app's, and sends what the wrist holds once the phone hears it.
    public func continueHere() async {
        guard isTakenOver else { return }
        isTakenOver = false
        do {
            try await mirror.begin()
        } catch {
            Logger.watch.error("The workout session did not begin again: \(error)")
            isTakenOver = true
            return
        }
        sendHeld()
        reschedule()
    }
}
