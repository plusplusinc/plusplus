import Foundation

/// The heart rate the Live Activity carries, and how an old one goes. In the app, readings, at the
/// pace of `WorkoutActivityPace`, and the moment the last one stops being fresh update the
/// activity (`WorkoutActivityUpdate.wake`). With the app asleep only the activity's one stale date
/// can take an old number away (`WorkoutActivityUpdate.staleDate`), and past it the card draws
/// none.
extension LiveWorkout {
    /// The latest `reading` where the activity shows it at `now`: this workout's and fresh, by
    /// the workout screen's rule (`HeartRate.shown(_:startedAt:at:locale:)`), with a set still
    /// to do.
    func activityHeartRate(_ reading: HeartRate?, at now: Date) -> HeartRate? {
        if let ended = loggingRunOutCount(at: now) {
            return ended.activityHeartRate(reading, at: now)
        }
        if case .allLogged = situation(at: now) {
            return nil
        }
        guard case .reading = HeartRate.shown(reading, startedAt: heartRateStart, at: now)
        else { return nil }
        return reading
    }
}
