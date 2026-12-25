import Foundation
import Testing
@testable import WorkoutStore

@Suite("How fast each exercise and set had the heart, for the line down a finished workout's list")
struct HeartRateLevelsTests {
    private let row = UUID()

    /// Sets an even way apart, each at its beats, on a line through them and, halfway between
    /// two, `rests`.
    private func levels(
        _ sets: [(exercise: String, beats: Double)],
        rests: [Double] = [],
    ) throws -> HeartRateLevels {
        let at = { (index: Int) in Double(index + 1) / 10 }
        let points = sets.enumerated().map { (at: at($0), beats: $1.beats) }
            + rests.enumerated().map { (at: at($0) + 0.05, beats: $1) }
        let line = HeartRateLine(marks: [], runs: [
            points.sorted { $0.at < $1.at }.map { .init(at: $0.at, level: 0, beats: $0.beats) },
        ])
        return try #require(HeartRateLevels(sets.enumerated().map { index, set in
            HeartRateSet(
                set: PlannedSet(row: row, round: index + 1, side: nil),
                exercise: set.exercise,
                name: "",
                place: "",
                spokenPlace: "",
                spokenAmount: "",
                at: at(index),
                level: 0,
                beats: nil,
                lineBeats: set.beats,
            )
        }, on: line))
    }

    private func isNear(_ one: Double?, _ other: Double) -> Bool {
        one.map { abs($0 - other) < 0.0001 } ?? false
    }

    @Test("From just under the slowest set to the fastest, an exercise at its sets' average")
    func scale() throws {
        let levels = try levels([("a", 104), ("a", 124), ("b", 150)])
        let first = try #require(levels.exercises["a"])
        #expect(first.beats == 114)
        #expect(isNear(first.level, 14.0 / 50))
        #expect(isNear(first.sets[0].level, 4.0 / 50))
        #expect(first.sets.map(\.beats) == [104, 124])
        #expect(first.sets.map(\.set.round) == [1, 2])
        #expect(isNear(levels.exercises["b"]?.level, 1))
        #expect(first.spoken(locale: Locale(identifier: "en_US"))
            == "Average heart rate 114 beats per minute")
        #expect(first.sets[0].text(locale: Locale(identifier: "en_US")) == "104\u{A0}bpm")
    }

    @Test("Sets much alike stay close together, at the low end")
    func alike() throws {
        let levels = try levels([("a", 120), ("b", 124)])
        #expect(isNear(levels.exercises["a"]?.level, 4.0 / 35))
        #expect(isNear(levels.exercises["b"]?.level, 8.0 / 35))
    }

    @Test("Between two sets it dips as far as the heart slowed, no lower than the scale")
    func dips() throws {
        let levels = try levels([("a", 120), ("a", 150), ("a", 150), ("a", 152)], rests: [
            90, 130, 151,
        ])
        let sets = try #require(levels.exercises["a"]?.sets)
        #expect(sets[0].dip == nil)
        #expect(sets[1].dip == 0)
        #expect(isNear(sets[2].dip, 14.0 / 36))
        #expect(sets[3].dip == nil, "It never slowed")
    }

    @Test("Between a superset exercise's sets, its partner's turn counts")
    func superset() throws {
        let levels = try levels([("a", 150), ("b", 120), ("a", 150)])
        #expect(isNear(levels.exercises["a"]?.sets[1].dip, 4.0 / 35))
        #expect(levels.exercises["b"]?.sets.count == 1)
    }
}
