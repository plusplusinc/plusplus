import Foundation

/// Where the heart rate stands against the current set's target.
public enum HeartRateStanding: Equatable, Sendable {
    /// No reading fresh enough to say (`HeartRate.shownFor`).
    case noReading
    /// The newest reading's beats a minute, and where they put the person. `beats` can be outside
    /// the target while `place` is still in range: only `outsideFor` makes it too low or too high.
    case reading(beats: Int, Place)

    public enum Place: Equatable, Sendable {
        case inRange
        case tooLow
        case tooHigh
    }

    /// The seconds outside the target, with no reading back inside, before it says so.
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

        let place = range.place(of: newest.beats)
        // Back to the first of the readings on this side in a row. One after a gap long enough to
        // have shown no reading starts its own wait.
        var first = newest
        for reading in heard.dropFirst() {
            guard range.place(of: reading.beats) == place,
                  first.at.timeIntervalSince(reading.at) <= HeartRate.shownFor
            else { break }
            first = reading
        }
        let outside = clock - max(began, workoutSession.clock(at: first.at))
        let isWarmingUp = place == .tooLow && clock - began < HeartRateStanding.warmsUpFor
        let isSaid = outside >= HeartRateStanding.outsideFor && !isWarmingUp
        return .reading(beats: newest.beats, isSaid ? place : .inRange)
    }

    /// The clock as the current set begins: its "Start in" over, or, with none, the rest before it.
    private var currentSetBegan: Double {
        setCount?.startClock ?? rest()?.leaveClock
            ?? workoutSession.sets.last?.clockWhenLogged ?? 0
    }
}

extension HeartRateRange {
    fileprivate func place(of beats: Int) -> HeartRateStanding.Place {
        if let low, beats < low {
            .tooLow
        } else if let high, beats > high {
            .tooHigh
        } else {
            .inRange
        }
    }
}
