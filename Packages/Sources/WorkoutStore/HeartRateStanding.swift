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
        case inRange
        case tooLow
        case tooHigh
    }

    /// The beats past the target's edge that count. At 3, simulated half hours along an edge
    /// changed place 13 times each on average; at 1, 32 times.
    static let margin = 3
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

        let place = range.place(of: newest.beats)
        // The readings on this side in a row. One after a gap long enough to have shown no reading
        // starts its own wait.
        var run = [newest]
        for reading in heard.dropFirst() {
            guard range.place(of: reading.beats) == place,
                  run[run.count - 1].at.timeIntervalSince(reading.at) <= HeartRate.shownFor
            else { break }
            run.append(reading)
        }
        let quietUntil = began + (place == .tooLow ? HeartRateStanding.warmsUpFor : 0)
        // Said once `margin` past for long enough, it stays said through the rest of the run,
        // nearer the edge or not.
        var isSaid = false
        var farSince: Double?
        func say(at clock: Double) {
            guard let farSince, clock >= quietUntil else { return }
            isSaid = isSaid || clock - farSince >= HeartRateStanding.outsideFor
        }
        for reading in run.reversed() {
            let heardAt = max(began, workoutSession.clock(at: reading.at))
            say(at: heardAt)
            farSince = range.isFar(reading.beats) ? farSince ?? heardAt : nil
        }
        say(at: clock)
        return .reading(beats: newest.beats, isSaid ? place : .inRange)
    }

    /// The clock as the current set begins: its "Start in" over, or, with none, the rest before it.
    private var currentSetBegan: Double {
        setCount?.startClock ?? rest()?.leaveClock
            ?? workoutSession.sets.last?.clockWhenLogged ?? 0
    }
}

extension HeartRateRange {
    /// Whether `beats` is `HeartRateStanding.margin` or more outside.
    fileprivate func isFar(_ beats: Int) -> Bool {
        low.map { $0 - beats >= HeartRateStanding.margin } == true
            || high.map { beats - $0 >= HeartRateStanding.margin } == true
    }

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
