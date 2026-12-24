import Foundation
import WorkoutStore

/// The heart rate the workout session reads, shown on the wrist and sent to the phone.
extension WatchWorkout {
    /// How old the last reading sent may get before the next goes though its number is the same:
    /// the phone drops one by its age (`HeartRate.shownFor`), as the Watch's pages do, so a
    /// heart rate holding still has to be said again before then, with a reading to spare.
    static let heartRateResend = HeartRate.shownFor / 2

    /// Takes a new `reading`, and sends it to the phone while the workout runs and is linked,
    /// if the number shown changed (`HeartRate.beats`) or the last one sent is getting old.
    /// Sent once: one lost on the way is made good by the next.
    func take(_ reading: HeartRate) {
        heartRate = reading
        guard hasSession, isInProgress, let session = linked?.sessionID else { return }
        if let sent = sentHeartRate, sent.session == session,
           sent.reading.beats == reading.beats,
           reading.at.timeIntervalSince(sent.reading.at) < Self.heartRateResend
        {
            return
        }
        sentHeartRate = (session, reading)
        send(.heartRate(WireHeartRate(reading)), session: session)
    }
}
