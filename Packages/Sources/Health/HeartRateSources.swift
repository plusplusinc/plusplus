import Foundation
import WorkoutStore

/// The heart rate Health holds over a stretch of time, kept apart by what recorded it: a Watch, a
/// chest strap, another app.
struct HeartRateSources {
    private var readings: [String: [HeartRate]] = [:]

    /// Health may merge readings close together at the same rate into one over their whole time;
    /// that one is read as one each `step`, as the Watch reads, so a steady stretch neither
    /// breaks the line nor counts for one reading of the average.
    static let step: TimeInterval = 5
    /// One held longer is no run of readings but another app's average, say: it counts for one,
    /// at its middle, so it can't outnumber a Watch with gaps.
    static let longestRun: TimeInterval = 60

    /// Takes `beatsPerMinute`, held over `time`, from `source`; outside `window`, nothing.
    mutating func take(
        _ beatsPerMinute: Double,
        over time: DateInterval,
        from source: String,
        in window: DateInterval,
    ) {
        guard let held = time.intersection(with: window) else { return }
        guard time.duration <= Self.longestRun else {
            let middle = held.start + held.duration / 2
            readings[source, default: []]
                .append(HeartRate(beatsPerMinute: beatsPerMinute, at: middle))
            return
        }
        readings[source, default: []] += stride(from: 0, through: held.duration, by: Self.step)
            .map { HeartRate(beatsPerMinute: beatsPerMinute, at: held.start + $0) }
    }

    /// The readings of the one source with the most, in order: two sources over the same time
    /// would zigzag between them. A tie goes to the first by name, so it is the same each time.
    var fullest: [HeartRate] {
        let source = readings.min { one, other in
            (-one.value.count, one.key) < (-other.value.count, other.key)
        }
        return (source?.value ?? []).sorted { $0.at < $1.at }
    }
}
