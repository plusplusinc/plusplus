import Foundation

/// How fast each exercise of a finished workout had the heart, and each of its sets, from 0 at
/// just under the slowest set to 1 at the fastest: what the line down the workout's list is drawn
/// from. The scale is the sets' own and covers at least `leastSpan` beats, so sets much alike stay
/// close together.
public struct HeartRateLevels: Equatable, Sendable {
    public struct Exercise: Equatable, Sendable {
        /// Its sets' average, in beats a minute.
        public let beats: Int
        public let level: Double
        /// Those with a reading, in the order done.
        public let sets: [Set]

        /// "Average heart rate 126 beats per minute", for VoiceOver.
        public func spoken(locale: Locale = .current) -> String {
            "Average heart rate \(beats.localized(locale)) beats per minute"
        }
    }

    public struct Set: Equatable, Sendable {
        /// The set, whole, as its exercise's own list has it (`ReviewedSet.id`).
        public let set: PlannedSet
        public let beats: Int
        public let level: Double
        /// How far the heart slowed between the exercise's set before this one and this one, a
        /// partner's turn in a superset included; nil for the first, and where it didn't slow.
        public let dip: Double?

        /// "126 bpm".
        public func text(locale: Locale = .current) -> String {
            "\(beats.localized(locale))\(noBreakSpace)bpm"
        }

        /// "126 beats per minute".
        public func spoken(locale: Locale = .current) -> String {
            "\(beats.localized(locale)) beats per minute"
        }
    }

    public let exercises: [WorkoutStore.Exercise.ID: Exercise]

    private static let leastSpan = 35.0
    /// How far under the slowest set the scale starts, in beats.
    private static let spare = 4.0

    /// `sets` in the order done; nil with none.
    init?(_ sets: [HeartRateSet], on line: HeartRateLine) {
        let beats = sets.map(\.lineBeats)
        guard let slowest = beats.min(), let fastest = beats.max() else { return nil }
        let low = slowest - Self.spare
        let span = max(fastest - low, Self.leastSpan)
        let level = { (beats: Double) in ((beats - low) / span).clamped(to: 0 ... 1) }
        let points = line.runs.flatMap(\.self)
        exercises = Dictionary(grouping: sets, by: \.exercise).mapValues { sets in
            let average = sets.map(\.lineBeats).reduce(0, +) / Double(sets.count)
            let befores = [nil] + sets.dropLast().map(Optional.some)
            return Exercise(
                beats: Int(average.rounded()),
                level: level(average),
                sets: zip(sets, befores).map { set, before in
                    let slowest = before.flatMap { before in
                        points.filter { before.at < $0.at && $0.at < set.at }.map(\.beats).min()
                            .flatMap { $0 < min(before.lineBeats, set.lineBeats) ? $0 : nil }
                    }
                    return Set(
                        set: set.set,
                        beats: Int(set.lineBeats.rounded()),
                        level: level(set.lineBeats),
                        dip: slowest.map(level),
                    )
                },
            )
        }
    }
}

extension HeartRateReadings {
    /// How fast each of `exercises` had the heart; nil with too few readings for a line, or none
    /// as a set was logged.
    public func levels(of exercises: [LoggedExercise]) -> HeartRateLevels? {
        line.flatMap { HeartRateLevels(sets(of: exercises, on: $0), on: $0) }
    }
}
