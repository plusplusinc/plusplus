import Foundation

/// A workout's heart rate over it.
public struct HeartRateLine: Equatable, Sendable {
    public struct Point: Equatable, Sendable {
        public let at: Double
        /// How far up what is drawn, from 0 to 1 (`HeartRateScale`).
        public let level: Double
        public let beats: Double
    }

    /// The heart rates at the foot and the top of what is drawn.
    public let range: ClosedRange<Double>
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

/// The heart rate read through a workout session, placed over it from its start, 0, to its end, 1,
/// pauses left out: the line, and where on it each set stands. One still running is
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

    /// How many points a running workout's line is drawn from, at most: finer than that, it reads
    /// as noise.
    private static let linePoints = 120
    /// The Watch reads about every five seconds; a gap longer than this breaks the line.
    private static let longestGap: TimeInterval = 60
    /// Fewer readings than this are no line, as from a Watch put on at the end.
    private static let fewestReadings = 6
    /// How far from the line, in seconds, a set can be logged and still be put at its end.
    private static let farthestFromLine: TimeInterval = 30

    /// The seconds it lasted, pauses left out; never zero, to divide by.
    var length: Double {
        max(
            workoutSession.clock(at: workoutSession.endedAt ?? workoutSession.startedAt),
            leastLength,
        )
    }

    /// How far into the workout `date` is, from 0 to 1.
    public func place(of date: Date) -> Double {
        (workoutSession.clock(at: date) / length).clamped(to: 0 ... 1)
    }

    /// Them drawn, every one, or nil with too few.
    public var line: HeartRateLine? {
        guard readings.count >= Self.fewestReadings else { return nil }
        let beats = readings.map(\.beatsPerMinute)
        guard let low = beats.min(), let highest = beats.max() else { return nil }
        let scale = HeartRateScale(low ... highest)
        return HeartRateLine(
            range: scale.range,
            runs: runs.map { run in
                run.map { reading in
                    HeartRateLine.Point(
                        at: place(of: reading.at),
                        level: scale.level(reading.beatsPerMinute),
                        beats: reading.beatsPerMinute,
                    )
                }
            },
        )
    }

    /// In runs apart by a gap.
    private var runs: [[HeartRate]] {
        readings.reduce(into: []) { runs, reading in
            if let last = runs.last?.last,
               reading.at.timeIntervalSince(last.at) <= Self.longestGap
            {
                runs[runs.count - 1].append(reading)
            } else {
                runs.append([reading])
            }
        }
    }

    /// In runs apart by a gap, each thinned to the mean of a few at a time, but for the highest,
    /// `peak`, drawn itself, so the line reaches what is said to be its highest.
    func thinnedRuns(peak: Double) -> [[(at: Double, beats: Double)]] {
        let size = max(1, (readings.count + Self.linePoints - 1) / Self.linePoints)
        return runs.map { run in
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

    /// How far into the workout `place` is, "12:30", in whole seconds gone by, as the workout's own
    /// time counts them.
    public func timeText(at place: Double, locale: Locale = .current) -> String {
        WorkoutSession.elapsedText(
            .seconds((place.clamped(to: 0 ... 1) * length).rounded(.down)),
            locale: locale,
        )
    }

    /// The least of the workout worth drawing across a chart: a minute, or all of a shorter one.
    public var leastWindow: Double {
        min(Self.leastWindowSeconds / length, 1)
    }

    /// The part of the workout to draw for a look at `item`: its superset's stretch, and some on
    /// each side for what came before and after. All of the workout where that is most of it, as
    /// for its only exercise, or one gone back to much later.
    public func window(
        on item: FinishedItem.ID,
        of items: [FinishedItem],
        spans: [HeartRateSpan],
    ) -> ClosedRange<Double> {
        let stretches = items.superset(of: item).flatMap { items.stretches(of: $0.id, on: spans) }
        guard let start = stretches.map(\.lowerBound).min(),
              let end = stretches.map(\.upperBound).max()
        else { return 0 ... 1 }
        let width = max((end - start) * (1 + 2 * Self.windowRoom), leastWindow)
        guard width < Self.mostWindow else { return 0 ... 1 }
        let lower = ((start + end - width) / 2).clamped(to: 0 ... 1 - width)
        return lower ... lower + width
    }

    private static let leastWindowSeconds: TimeInterval = 60
    /// How much of an exercise's own stretch is drawn on each side of it.
    private static let windowRoom = 0.15
    /// Any more of the workout than this may as well be all of it.
    private static let mostWindow = 0.8

    /// The reading nearest `place`, or nil with none as near as a set must be to the line.
    func nearest(to place: Double) -> HeartRate? {
        let far = { (reading: HeartRate) in abs(self.place(of: reading.at) - place) }
        return readings.min { far($0) < far($1) }
            .flatMap { far($0) <= Self.farthestFromLine / length ? $0 : nil }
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
