import Foundation
import WorkoutStore

/// The heart rate Health holds over a stretch of time, kept apart by what recorded it: a Watch, a
/// chest strap, another app.
struct HeartRateSources {
    /// What one of them recorded: how many samples Health holds of it, and them as readings.
    private struct Source {
        var samples = 0
        var readings: [HeartRate] = []
    }

    private var sources: [String: Source] = [:]

    /// Health may merge readings close together at the same rate into one over their whole time;
    /// that one is read as one each `step`, as the Watch reads, so a steady stretch neither
    /// breaks the line nor counts for one reading of the average.
    static let step: TimeInterval = 5
    /// One held longer is no run of readings but another app's average, say: it is read as one, at
    /// its middle.
    static let longestRun: TimeInterval = 60

    /// Takes `beatsPerMinute`, held over `time`, from `source`; outside `window`, nothing.
    mutating func take(
        _ beatsPerMinute: Double,
        over time: DateInterval,
        from source: String,
        in window: DateInterval,
    ) {
        guard let held = time.intersection(with: window) else { return }
        sources[source, default: Source()].samples += 1
        guard time.duration <= Self.longestRun else {
            let middle = held.start + held.duration / 2
            sources[source, default: Source()].readings
                .append(HeartRate(beatsPerMinute: beatsPerMinute, at: middle))
            return
        }
        sources[source, default: Source()].readings +=
            stride(from: 0, through: held.duration, by: Self.step)
            .map { HeartRate(beatsPerMinute: beatsPerMinute, at: held.start + $0) }
    }

    /// The readings of the one source with the most samples, in order: two sources over the same
    /// time would zigzag between them. Samples, not the readings each is read as: another app's
    /// one average over a minute was 13 of those, more than a Watch with gaps had. A tie goes to
    /// the first by name, so it is the same each time.
    var fullest: [HeartRate] {
        let source = Self.fullest(of: sources.mapValues(\.samples))
        return (source.flatMap { sources[$0] }?.readings ?? []).sorted { $0.at < $1.at }
    }

    /// The source with the most of `samples`, a tie going to the first by name.
    static func fullest(of samples: [String: Int]) -> String? {
        samples.min { one, other in (-one.value, one.key) < (-other.value, other.key) }?.key
    }
}
