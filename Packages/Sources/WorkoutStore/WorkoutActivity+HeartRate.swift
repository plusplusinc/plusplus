import Foundation

/// The heart rate the Live Activity carries, and how an old one goes. In the app, each reading
/// and the moment the last one stops being fresh update the activity (`activityWake`). With the
/// app asleep only the activity's one stale date can take an old number away
/// (`activityStaleDate`), and past it the card draws none.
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

    /// When the activity sent at `now` goes stale: at its next change (`activityChange(after:)`),
    /// so the card moves on with the app asleep, or, with none ahead, as the `reading` it shows
    /// stops being fresh. There is one stale date, so while a count runs with the app asleep, an
    /// old heart rate can stay until that count ends.
    public func activityStaleDate(after now: Date, heartRate reading: HeartRate?) -> Date? {
        activityChange(after: now) ?? activityHeartRate(reading, at: now)?.stale
    }

    /// When the app, awake, next brings the activity up to date with nothing written: at its next
    /// change or as the `reading` it shows stops being fresh, whichever is first.
    public func activityWake(after now: Date, heartRate reading: HeartRate?) -> Date? {
        [activityChange(after: now), activityHeartRate(reading, at: now)?.stale]
            .compactMap(\.self)
            .min()
    }
}
