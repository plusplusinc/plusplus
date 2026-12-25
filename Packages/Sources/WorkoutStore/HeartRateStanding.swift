import Foundation

/// Where the heart rate stands against the current set's target.
public enum HeartRateStanding: Equatable, Sendable {
    /// No reading fresh enough to say (`HeartRate.shownFor`).
    case noReading
    /// The newest reading's beats a minute, and where they put the person. `beats` can be outside
    /// the target while `place` is still in range: only `margin` past it for `outsideFor` makes it
    /// too low or too high.
    case reading(beats: Int, Place)

    public enum Place: Equatable, Sendable {
        /// Outside, with no reading in range yet this set, or since too low, too high, or no
        /// reading, and not said to be too low or too high.
        case notReached
        case inRange
        case tooLow
        case tooHigh
    }

    /// The beats past the target's edge that count. At 4, simulated half hours along an edge
    /// changed place 6 times each on average; at 1, 32 times.
    static let margin = 4
    /// The seconds `margin` past the target before it says so.
    static let outsideFor = 10.0
    /// The seconds into each set before it says too low, as the heart rate climbs.
    static let warmsUpFor = 90.0
}

extension LiveWorkout {
    /// The heart rate to hold through the current set, with `zones`, the person's: nil with no
    /// target, or on a timed set over before a "too low" could come.
    public func heartRateRange(in zones: [HeartRateRange]) -> HeartRateRange? {
        guard let set = currentSet, let row = currentExercise,
              let range = row.plan.heartRateTarget?.range(in: zones)
        else { return nil }
        if case let .time(seconds) = row.plannedNumbers(round: set.round).target,
           Double(seconds) <= HeartRateStanding.warmsUpFor
        {
            return nil
        }
        return range
    }

    /// Where `readings`, in order, stand at `now` against the current set's target; nil with none
    /// (`heartRateRange(in:)`), or before the set begins. Every wait is on the workout's clock, so
    /// a pause uses up none of it. By whole beats, as the phone and the Watch both have.
    public func heartRateStanding(
        _ readings: [HeartRate],
        in zones: [HeartRateRange],
        at now: Date,
    ) -> HeartRateStanding? {
        let clock = workoutSession.clock(at: now)
        let began = currentSetBegan
        guard let range = heartRateRange(in: zones), clock >= began else { return nil }
        let heard = readings.reversed().drop { $0.at > now }
        guard let newest = heard.first, now.timeIntervalSince(newest.at) <= HeartRate.shownFor
        else { return .noReading }

        // The set's readings, from the last one before it, which still stands as it begins.
        let set = heard.prefix { workoutSession.clock(at: $0.at) > began }.count + 1
        var tracker = PlaceTracker(range: range, began: began)
        for reading in heard.prefix(set).reversed() {
            tracker.hear(reading, clock: max(began, workoutSession.clock(at: reading.at)))
        }
        tracker.wait(until: clock)
        return .reading(beats: newest.beats, tracker.place)
    }

    /// The clock as the current set begins: its "Start in" over, or, with none, the rest before it.
    private var currentSetBegan: Double {
        setCount?.startClock ?? rest()?.leaveClock
            ?? workoutSession.sets.last?.clockWhenLogged ?? 0
    }
}

/// Follows a set's readings, in order, to where they put the person.
private struct PlaceTracker {
    let range: HeartRateRange
    /// The workout's clock as the set began.
    let began: Double
    private(set) var place = HeartRateStanding.Place.notReached
    /// The side of the range the last reading was on; nil in it.
    private var side: HeartRateStanding.Place?
    /// The clock at the first of the readings `margin` past that side in a row.
    private var farSince: Double?
    private var last: Date?

    init(range: HeartRateRange, began: Double) {
        self.range = range
        self.began = began
    }

    mutating func hear(_ reading: HeartRate, clock: Double) {
        if let last, reading.at.timeIntervalSince(last) > HeartRate.shownFor {
            // After a gap long enough to have shown no reading, it starts over.
            (place, side, farSince) = (.notReached, nil, nil)
        } else {
            wait(until: clock)
        }
        last = reading.at
        guard let outside = range.side(of: reading.beats) else {
            (place, side, farSince) = (.inRange, nil, nil)
            return
        }
        if outside != side {
            farSince = nil
            // Straight past the range: no longer too low, and not in range either.
            if place != .inRange {
                place = .notReached
            }
        }
        side = outside
        farSince = range.isFar(reading.beats) ? farSince ?? clock : nil
    }

    /// Says too low or too high once `margin` past for long enough; it then stays said, nearer the
    /// edge or not, until a reading in range.
    mutating func wait(until clock: Double) {
        guard let side, let farSince, clock - farSince >= HeartRateStanding.outsideFor,
              side != .tooLow || clock - began >= HeartRateStanding.warmsUpFor
        else { return }
        place = side
    }
}

extension HeartRateRange {
    /// Whether `beats` is `HeartRateStanding.margin` or more outside.
    fileprivate func isFar(_ beats: Int) -> Bool {
        low.map { $0 - beats >= HeartRateStanding.margin } == true
            || high.map { beats - $0 >= HeartRateStanding.margin } == true
    }

    /// The side of it `beats` is on; nil in it.
    fileprivate func side(of beats: Int) -> HeartRateStanding.Place? {
        if let low, beats < low {
            .tooLow
        } else if let high, beats > high {
            .tooHigh
        } else {
            nil
        }
    }
}
