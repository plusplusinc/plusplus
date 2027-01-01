import Foundation

/// The Live Activity as it should stand at a moment: what it shows, and when that next changes
/// with nothing written.
public struct WorkoutActivityUpdate: Equatable, Sendable {
    public var state: WorkoutActivityState
    /// The workout's next change (`LiveWorkout.activityChange(after:)`).
    public var change: Date?
    /// When the heart rate shown stops being fresh; nil with none shown.
    public var heartRateStale: Date?

    /// The stale date the activity is given: the workout's next change, so the card moves on with
    /// the app asleep, or, with none ahead, when its heart rate stops being fresh. The app, awake,
    /// takes an old number off on time (`wake`); asleep, it stays until iOS redraws the stale card,
    /// about 120 seconds after the last update at the soonest (seen in the simulator's log), or,
    /// with a count running, until that count ends.
    public var staleDate: Date? {
        change ?? heartRateStale
    }

    /// When the app, awake, next works the activity out again with nothing written: at the
    /// workout's next change or as the heart rate stops being fresh, whichever is first.
    public var wake: Date? {
        [change, heartRateStale].compactMap(\.self).min()
    }

    /// Whether the app is to stay awake for the next change: only while "Start in" runs, 11 seconds
    /// at most. The card would otherwise read 0:00 into the set until iOS redraws it (`staleDate`).
    public var holdsAppAwake: Bool {
        state.startInEnd != nil && !state.isPaused
    }

    /// Whether the workout is as `other` has it, so only the heart rate, and the stale date it
    /// moves, can differ.
    func isSameWorkout(as other: Self) -> Bool {
        state.withoutHeartRate == other.state.withoutHeartRate && change == other.change
    }
}

extension WorkoutActivityState {
    /// The state as with no Watch.
    fileprivate var withoutHeartRate: Self {
        var state = self
        state.heartRate = nil
        state.hadHeartRate = false
        state.whenCountEnds = whenCountEnds.map(\.withoutHeartRate)
        return state
    }
}

extension LiveWorkout {
    /// The Live Activity to have at `now`; nil when there is none (`activityState(at:)`).
    /// `heartRate` is the Watch's latest reading, and `hadHeartRate` whether an earlier launch had
    /// one. It reads as the phone does, an exercise swapped partway in two (`WorkoutParts`).
    public func activityUpdate(
        at now: Date,
        heartRate: HeartRate? = nil,
        hadHeartRate: Bool = false,
        locale: Locale = .current,
    ) -> WorkoutActivityUpdate? {
        let live = parts.shown
        return live.activityState(
            at: now,
            heartRate: heartRate,
            hadHeartRate: hadHeartRate,
            locale: locale,
        ).map { state in
            WorkoutActivityUpdate(
                state: state,
                change: live.activityChange(after: now),
                heartRateStale: live.activityHeartRate(heartRate, at: now)?.stale,
            )
        }
    }
}

/// When the Live Activity's updates go to the system. The Watch can send a reading every second,
/// far more updates than an activity needs, so one that changes only the heart rate goes no
/// sooner than `heartRateGap` after the last update. A change to the workout goes at once.
public struct WorkoutActivityPace: Sendable {
    public static let heartRateGap: TimeInterval = 5

    private var sent: (update: WorkoutActivityUpdate, at: Date)?

    public init() { }

    /// When `update`, worked out at `now`, is to go: `now`, or later for a heart rate that waits;
    /// nil when it shows what the last one sent does. At a later date, work the update out again
    /// rather than keep this one, so the newest reading goes.
    public func due(_ update: WorkoutActivityUpdate, at now: Date) -> Date? {
        guard let sent else { return now }
        if update.state == sent.update.state, update.staleDate == sent.update.staleDate {
            return nil
        }
        let takesHeartRateOff = update.state.heartRate == nil && sent.update.state.heartRate != nil
        guard update.isSameWorkout(as: sent.update), !takesHeartRateOff else { return now }
        // The wait never holds the number showing past its time.
        let gapEnd = sent.at + Self.heartRateGap
        return max(now, min(gapEnd, sent.update.heartRateStale ?? gapEnd))
    }

    /// Notes that `update` went at `now`, from which the next heart rate's wait counts.
    public mutating func send(_ update: WorkoutActivityUpdate, at now: Date) {
        sent = (update, now)
    }
}
