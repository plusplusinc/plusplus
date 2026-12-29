import Foundation

/// A workout's heart rate while it runs, over at least its first five minutes: across, 0 is its
/// start and 1 the end of those five minutes, or now once it is past them, pauses left out.
public struct LiveHeartRate: Equatable, Sendable {
    /// Where nothing was read, from the last reading before it, level to the next one or to now.
    public struct Gap: Equatable, Sendable {
        public let from: HeartRateLine.Point
        public let to: Double
    }

    /// Up to the newest reading; none before the first.
    public let runs: [[HeartRateLine.Point]]
    public let gaps: [Gap]
    /// Where now is across.
    public let now: Double
    /// Beats a minute, from the lowest there is room for to the highest: a usual workout's, wider
    /// once readings leave it.
    public let range: ClosedRange<Double>
    /// The round heart rates lined across it, lowest first.
    public let lines: [Int]
    /// Its sets on the line; on a gap, where nothing was read, with no heart rate.
    public let sets: [HeartRateSet]
    /// Nil until there is a minute of readings: before that the three are nearly one number.
    public let summary: HeartRateSummary?

    static let leastSeconds: TimeInterval = 300
    static let usualRange = 70.0 ... 130
    static let summarizedAfter: TimeInterval = 60
}

/// A workout's lowest, average, and highest heart rate, in whole beats a minute.
public struct HeartRateSummary: Equatable, Sendable {
    public let low: Int
    public let average: Int
    public let high: Int

    public init?(of readings: [HeartRate]) {
        let beats = readings.map(\.beatsPerMinute)
        guard let low = beats.min(), let high = beats.max() else { return nil }
        self.low = Int(low.rounded())
        average = HeartRateReadings.average(beats)
        self.high = Int(high.rounded())
    }

    /// "low 106", "avg 123", "high 151".
    public func figures(locale: Locale = .current) -> [String] {
        [
            "low \(low.localized(locale))",
            "avg \(average.localized(locale))",
            "high \(high.localized(locale))",
        ]
    }

    /// "Average 134, high 151 beats per minute", an exercise's for VoiceOver.
    public func spokenHigh(locale: Locale = .current) -> String {
        "Average \(average.localized(locale)), high \(high.localized(locale)) beats per minute"
    }

    /// For VoiceOver.
    public func spoken(locale: Locale = .current) -> String {
        "Low \(low.localized(locale)), average \(average.localized(locale)), "
            + "high \(high.localized(locale)) beats per minute"
    }
}

extension HeartRate {
    /// Whole minutes since it was read.
    public func minutes(at now: Date) -> Int {
        Int(now.timeIntervalSince(at) / 60)
    }

    /// "last reading 2 min ago", or "last reading 40s ago" under a minute.
    public func agoText(at now: Date, locale: Locale = .current) -> String {
        let minutes = minutes(at: now)
        let seconds = max(Int(now.timeIntervalSince(at)), 0)
        return minutes == 0
            ? "last reading \(seconds.localized(locale))s ago"
            : "last reading \(minutes.localized(locale)) min ago"
    }
}

extension LiveWorkout {
    /// Its heart rate at `now` from `readings`, with the sets of `exercises`, each out of how many
    /// are planned. While the newest reading `isFresh` the line runs level on to now; once it
    /// isn't, that is a gap.
    public func heartRate(
        with readings: [HeartRate],
        isFresh: Bool,
        exercises: [LoggedExercise],
        at now: Date,
        locale: Locale = .current,
    ) -> LiveHeartRate {
        let soFar = soFar(with: readings, at: now)
        let place = soFar.place(of: workoutSession.pausedAt ?? now)
        let taken = soFar.readings
        let beats = taken.map(\.beatsPerMinute)
        let scale = HeartRateScale(widening: LiveHeartRate.usualRange, over: beats)
        let point = { (at: Double, beats: Double) in
            HeartRateLine.Point(at: at, level: scale.level(beats), beats: beats)
        }
        let peak = beats.max()
        var runs = soFar.thinnedRuns { $0.beatsPerMinute == peak }
            .map { $0.map { point($0.at, $0.beats) } }
        // Up to the newest itself, not to the mean it is thinned into.
        if let newest = taken.last.map({ point(soFar.place(of: $0.at), $0.beatsPerMinute) }),
           runs[runs.count - 1].last != newest
        {
            runs[runs.count - 1].append(newest)
        }
        var gaps = zip(runs, runs.dropFirst()).compactMap { run, next in
            run.last.flatMap { last in next.first.map { LiveHeartRate.Gap(from: last, to: $0.at) } }
        }
        if !isFresh, let last = runs.last?.last {
            gaps.append(.init(from: last, to: place))
        }
        let line = HeartRateLine(
            range: scale.range,
            runs: Self.joined(runs, upTo: place),
        )
        let sets = soFar.sets(
            of: exercises,
            on: line,
            planned: plannedSets,
            locale: locale,
        )
        .map { set in
            var set = set
            if gaps.contains(where: { $0.from.at < set.at && set.at <= $0.to }) {
                set.beats = nil
            }
            return set
        }
        let length = taken.last.map { $0.at.timeIntervalSince(taken[0].at) } ?? 0
        return LiveHeartRate(
            runs: runs,
            gaps: gaps,
            now: place,
            range: scale.range,
            lines: scale.lines,
            sets: sets,
            summary: length >= LiveHeartRate.summarizedAfter ? soFar.summary : nil,
        )
    }

    /// `readings` over the workout as if it had finished at `now`, drawn over five minutes at
    /// least. Those taken in the pause it is in are left out, as a finished workout's are: a pause
    /// has no length. One from Start's countdown stands at the start until the first after it.
    private func soFar(with readings: [HeartRate], at now: Date) -> HeartRateReadings {
        let pausedAt = workoutSession.pausedAt ?? .distantFuture
        var ended = workoutSession
        ended.endedAt = max(now, workoutSession.startedAt)
        let over = { [ended] (readings: [HeartRate]) in
            HeartRateReadings(readings, of: ended, leastLength: LiveHeartRate.leastSeconds)
        }
        let soFar = over(readings.filter { $0.at <= pausedAt })
        guard soFar.readings.isEmpty,
              var early = readings.last(where: { $0.at < ended.startedAt })
        else { return soFar }
        early.at = ended.startedAt
        return over([early])
    }

    /// `runs` as one, level over the gaps between them and on to `end`, for sets to sit on.
    private static func joined(
        _ runs: [[HeartRateLine.Point]],
        upTo end: Double,
    ) -> [[HeartRateLine.Point]] {
        let level = { (point: HeartRateLine.Point, at: Double) in
            HeartRateLine.Point(at: at, level: point.level, beats: point.beats)
        }
        let whole = runs.reduce(into: [HeartRateLine.Point]()) { whole, run in
            if let last = whole.last, let first = run.first {
                whole.append(level(last, first.at))
            }
            whole += run
        }
        guard let last = whole.last else { return [] }
        return [whole + [level(last, end)]]
    }

    /// How many sets of each exercise the workout plans, over all its rows.
    private var plannedSets: [Exercise.ID: Int] {
        workout.exercises.reduce(into: [:]) { $0[$1.exercise.id, default: 0] += $1.plan.sets }
    }
}
