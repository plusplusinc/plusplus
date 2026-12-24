import Foundation

/// A workout's heart rate over it.
public struct HeartRateLine: Equatable, Sendable {
    public struct Point: Equatable, Sendable {
        public let at: Double
        /// How far up what is drawn, from 0 to 1 (`HeartRateScale`).
        public let level: Double
        public let beats: Double
    }

    /// A round heart rate, lined across.
    public struct Mark: Equatable, Sendable {
        public let beats: Int
        public let level: Double
    }

    /// Two or three, lowest first.
    public let marks: [Mark]
    /// The line, broken where the Watch stopped reading for a while.
    public let runs: [[Point]]
}

/// A set done, where it stands on the heart rate line.
public struct HeartRateSet: Equatable, Sendable {
    /// The set, whole, as its exercise's own list has it (`ReviewedSet.id`).
    public let set: PlannedSet
    public let exercise: Exercise.ID
    public let name: String
    /// "Set 2 of 3".
    let place: String
    let spokenPlace: String
    let spokenAmount: String
    public let at: Double
    public let level: Double
    /// Beats a minute as it was logged, whole; nil for one in a running workout with no reading
    /// then.
    public internal(set) var beats: Int?
    /// How high the line is there, in beats a minute.
    public let lineBeats: Double

    /// "Set 2 of 3 · 148 bpm".
    public func detail(locale: Locale = .current) -> String {
        place + (beats.map { " · \($0.localized(locale)) bpm" } ?? "")
    }

    /// "Pull-up, set 2 of 3, 5 reps, 148 beats per minute", for VoiceOver.
    public func spoken(locale: Locale = .current) -> String {
        "\(name), \(spokenPlace), \(spokenAmount)"
            + (beats.map { ", \($0.localized(locale)) beats per minute" } ?? "")
    }
}

/// The part of a workout's heart rate that one exercise drove.
public struct ExerciseHeartRate: Equatable, Sendable {
    /// Where on the line, in order; a superset's exercise, done by turns, has several.
    public let stretches: [ClosedRange<Double>]
    public let average: Int
    public let highest: Int

    /// "avg 138 · high 160 bpm".
    public func detail(locale: Locale = .current) -> String {
        "avg \(average.localized(locale)) · high \(highest.localized(locale)) bpm"
    }

    /// "Heart rate 138 on average, 160 at its highest", for VoiceOver.
    public func spoken(locale: Locale = .current) -> String {
        "Heart rate \(average.localized(locale)) on average, "
            + "\(highest.localized(locale)) at its highest"
    }
}

/// The heart rate read through a workout session, placed over it from its start, 0, to its end, 1,
/// pauses left out: the line, and where on it each set and exercise stands. One still running is
/// placed as if it had ended now (`LiveHeartRate`).
public struct HeartRateReadings: Equatable, Sendable {
    /// In order, those from before the workout's time started, after its end, or in a pause left
    /// out: a pause has no length to draw them along. None of a session with no end.
    public let readings: [HeartRate]
    private let workoutSession: WorkoutSession
    /// The least seconds they are drawn over: more than it lasted, for one still running; never
    /// zero, to divide by.
    private let leastLength: TimeInterval

    public init(_ readings: [HeartRate], of workoutSession: WorkoutSession) {
        self.init(readings, of: workoutSession, leastLength: 1)
    }

    init(
        _ readings: [HeartRate],
        of workoutSession: WorkoutSession,
        leastLength: TimeInterval,
    ) {
        self.workoutSession = workoutSession
        self.leastLength = leastLength
        let isPaused = { (date: Date) in
            workoutSession.pauses.contains { $0.start < date && date < $0.end }
        }
        self.readings = workoutSession.endedAt.map { end in
            readings
                .filter { $0.at >= workoutSession.startedAt && $0.at <= end && !isPaused($0.at) }
                .sorted { $0.at < $1.at }
        } ?? []
    }

    /// Nil with no readings.
    public var summary: HeartRateSummary? {
        HeartRateSummary(of: readings)
    }

    /// How many points the line is drawn from, at most: finer than that, it reads as noise.
    private static let linePoints = 120
    /// The Watch reads about every five seconds; a gap longer than this breaks the line.
    private static let longestGap: TimeInterval = 60
    /// Fewer readings than this are no line, as from a Watch put on at the end.
    private static let fewestReadings = 6
    /// How far from the line, in seconds, a set can be logged and still be put at its end.
    private static let farthestFromLine: TimeInterval = 30

    /// The seconds it lasted, pauses left out; never zero, to divide by.
    private var length: Double {
        max(
            workoutSession.clock(at: workoutSession.endedAt ?? workoutSession.startedAt),
            leastLength,
        )
    }

    func place(of date: Date) -> Double {
        (workoutSession.clock(at: date) / length).clamped(to: 0 ... 1)
    }

    /// Them drawn, or nil with too few.
    public var line: HeartRateLine? {
        guard readings.count >= Self.fewestReadings else { return nil }
        let beats = readings.map(\.beatsPerMinute)
        guard let highest = beats.max() else { return nil }
        let runs = thinnedRuns(peak: highest)
        let drawn = runs.joined().map(\.beats)
        guard let low = drawn.min() else { return nil }
        let scale = HeartRateScale(low ... highest)
        return HeartRateLine(
            marks: scale.lines.map { .init(beats: $0, level: scale.level(Double($0))) },
            runs: runs.map { run in
                run.map { point in
                    HeartRateLine.Point(
                        at: point.at,
                        level: scale.level(point.beats),
                        beats: point.beats,
                    )
                }
            },
        )
    }

    /// In runs apart by a gap, each thinned to the mean of a few at a time, but for the highest,
    /// `peak`, drawn itself, so the line reaches what is said to be its highest.
    func thinnedRuns(peak: Double) -> [[(at: Double, beats: Double)]] {
        let size = max(1, (readings.count + Self.linePoints - 1) / Self.linePoints)
        return readings.reduce(into: [[HeartRate]]()) { runs, reading in
            if let last = runs.last?.last,
               reading.at.timeIntervalSince(last.at) <= Self.longestGap
            {
                runs[runs.count - 1].append(reading)
            } else {
                runs.append([reading])
            }
        }
        .map { run in
            stride(from: 0, to: run.count, by: size).map { start in
                let part = run[start ..< min(start + size, run.count)]
                if let highest = part.first(where: { $0.beatsPerMinute == peak }) {
                    return (at: place(of: highest.at), beats: peak)
                }
                let mean = part.map(\.beatsPerMinute).reduce(0, +) / Double(part.count)
                return (at: place(of: part[part.startIndex + part.count / 2].at), beats: mean)
            }
        }
    }

    static func average(_ beats: [Double]) -> Int {
        Int((beats.reduce(0, +) / Double(beats.count)).rounded())
    }

    /// Each set of `exercises` on `line`, in the order done, a set done a side at a time at its
    /// last side. One logged while the Watch wasn't reading isn't on the line, and is left out.
    /// Each is out of the sets done, or of those `planned` in a workout still running.
    public func sets(
        of exercises: [LoggedExercise],
        on line: HeartRateLine,
        planned: [Exercise.ID: Int] = [:],
        locale: Locale = .current,
    ) -> [HeartRateSet] {
        let sets = exercises.flatMap { exercise in
            exercise.rounds.enumerated().compactMap { index, round -> HeartRateSet? in
                let slack = Self.farthestFromLine / length
                guard let logged = round.sides.map(\.loggedAt).max(),
                      let point = line.point(at: place(of: logged), within: slack)
                else { return nil }
                let (number, count) = (
                    (index + 1).localized(locale),
                    max(exercise.rounds.count, planned[exercise.id] ?? 0).localized(locale),
                )
                return HeartRateSet(
                    set: round.sides[0].planned.wholeSet,
                    exercise: exercise.id,
                    name: exercise.name,
                    place: "Set \(number) of \(count)",
                    spokenPlace: "set \(number) of \(count)",
                    spokenAmount: round.counted.numbers.target.spokenText(locale: locale),
                    at: point.at,
                    level: point.level,
                    beats: Int(point.beats.rounded()),
                    lineBeats: point.beats,
                )
            }
        }
        return sets.enumerated()
            .sorted { ($0.element.at, $0.offset) < ($1.element.at, $1.offset) }
            .map(\.element)
    }

    /// What each exercise drove of the heart rate (`HeartRateStretches`), with its average and
    /// highest over it; none for one with no reading in it.
    public func byExercise() -> [Exercise.ID: ExerciseHeartRate] {
        let logs = workoutSession.sets.map {
            (exercise: $0.exerciseID, at: workoutSession.clock(at: $0.loggedAt))
        }
        let length = length
        return HeartRateStretches.of(logs, length: length).compactMapValues { stretches in
            let beats = readings.compactMap { reading in
                let at = workoutSession.clock(at: reading.at)
                // One right where two meet is the earlier's.
                let isOwn = stretches.contains {
                    $0.contains(at) && (at > $0.lowerBound || at == 0)
                }
                return isOwn ? reading.beatsPerMinute : nil
            }
            guard let highest = beats.max() else { return nil }
            return ExerciseHeartRate(
                stretches: stretches.map { $0.lowerBound / length ... $0.upperBound / length },
                average: Self.average(beats),
                highest: Int(highest.rounded()),
            )
        }
    }
}

/// Which seconds of a workout each exercise drove its heart rate through.
enum HeartRateStretches {
    /// Heart rate follows effort late: how much of the gap to the next set is still the last
    /// one's doing, and the most seconds of it.
    static let share = 1.0 / 3
    static let mostSeconds = 30.0

    /// Each set's time is from the set before it to its own log, both moved on by the lag;
    /// consecutive sets of one exercise join up. `logs` are when each set was logged, in seconds
    /// from the start of a workout `length` long.
    static func of(
        _ logs: [(exercise: Exercise.ID, at: Double)],
        length: Double,
    ) -> [Exercise.ID: [ClosedRange<Double>]] {
        let logs = logs.sorted { $0.at < $1.at }
        var stretches: [Exercise.ID: [ClosedRange<Double>]] = [:]
        var start = 0.0
        var last: Exercise.ID?
        for (index, log) in logs.enumerated() {
            // Nothing follows the last, so the whole lag is its own, as far as the finish.
            let lag = index + 1 < logs.count
                ? min((logs[index + 1].at - log.at) * share, mostSeconds) : mostSeconds
            let end = min(max(log.at + lag, start), max(length, start))
            if last == log.exercise, let joined = stretches[log.exercise]?.popLast() {
                stretches[log.exercise]?.append(joined.lowerBound ... end)
            } else {
                stretches[log.exercise, default: []].append(start ... end)
            }
            start = end
            last = log.exercise
        }
        return stretches
    }
}

extension HeartRateLine {
    /// The line at `place`, between the points on either side of it, or at the end of a run no
    /// farther than `slack` from it; nil where the line is broken.
    func point(at place: Double, within slack: Double) -> Point? {
        for run in runs {
            guard let after = run.firstIndex(where: { $0.at >= place }), after > 0 else { continue }
            let (one, other) = (run[after - 1], run[after])
            let share = other.at > one.at ? (place - one.at) / (other.at - one.at) : 1
            return Point(
                at: place,
                level: one.level + (other.level - one.level) * share,
                beats: one.beats + (other.beats - one.beats) * share,
            )
        }
        let ends = runs.flatMap { [$0.first, $0.last].compactMap(\.self) }
        return ends.filter { abs($0.at - place) <= slack }
            .min { abs($0.at - place) < abs($1.at - place) }
    }
}
