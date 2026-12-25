import Foundation
import Testing
@testable import WorkoutStore

@Suite("How fast each exercise and set of a finished workout had the heart")
struct HeartRateBeatsTests {
    @Test("An exercise's is its sets' average, a superset's each its own")
    func average() throws {
        let row = UUID()
        let sets = [("a", 104.0), ("b", 150), ("a", 124.4)].enumerated().map { index, set in
            HeartRateSet(
                set: PlannedSet(row: row, round: index + 1, side: nil),
                exercise: set.0,
                name: "",
                place: "",
                spokenPlace: "",
                spokenAmount: "",
                at: Double(index) / 10,
                level: 0,
                beats: nil,
                lineBeats: set.1,
            )
        }
        let beats = HeartRateBeats(sets)
        let first = try #require(beats.exercises["a"])
        let locale = Locale(identifier: "en_US")
        #expect(first.beats == 114)
        #expect(first.sets.map(\.beats) == [104, 124])
        #expect(first.sets.map(\.set.round) == [1, 3])
        #expect(beats.exercises["b"]?.beats == 150)
        #expect(first.spoken(locale: locale) == "Average heart rate 114 beats per minute")
        #expect(first.sets[0].text(locale: locale) == "104\u{A0}bpm")
    }
}
