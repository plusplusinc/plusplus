import Foundation

/// How fast each exercise of a finished workout had the heart, and each of its sets.
public struct HeartRateBeats: Equatable, Sendable {
    public struct Exercise: Equatable, Sendable {
        /// Its sets' average, in beats a minute.
        public let beats: Int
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

    /// `sets` in the order done.
    public init(_ sets: [HeartRateSet]) {
        exercises = Dictionary(grouping: sets, by: \.exercise).mapValues { sets in
            Exercise(
                beats: HeartRateReadings.average(sets.map(\.lineBeats)),
                sets: sets.map { Set(set: $0.set, beats: Int($0.lineBeats.rounded())) },
            )
        }
    }
}
