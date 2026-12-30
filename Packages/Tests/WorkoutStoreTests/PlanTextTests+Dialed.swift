import Foundation
import Testing
@testable import WorkoutStore

/// How a part reads in the exercise's sheet with its row open: every number in the shape its
/// ruler keeps, over a line for each set.
extension PlanTextTests {
    private static let english = Locale(identifier: "en_US")

    private static func dialed(_ row: WorkoutExercise, _ part: PlanPart) -> String {
        WatchFaceTests.plain(row.dialedValue(of: part, locale: english))
    }

    private static func varied(
        _ name: String = "Goblet squat",
        weights: [Double],
    ) throws -> WorkoutExercise {
        try WorkoutExercise.builtIn(name) {
            $0.sets = weights.count
            $0.weightBySet = SetValues(isVariable: true, values: weights)
        }
    }

    @Test("An open row lists up to three sets, alike or not, and past three reads their range")
    func dialedList() throws {
        #expect(try Self.dialed(Self.varied(weights: [30, 37.5, 40]), .weight)
            == "30.0, 37.5, 40.0 lb")
        // Alike, still a list, so a drag past another set's number doesn't fold it up.
        #expect(try Self.dialed(Self.varied(weights: [35, 35, 35]), .weight)
            == "35.0, 35.0, 35.0 lb")
        #expect(try Self.dialed(Self.varied(weights: [30, 35, 40, 45]), .weight)
            == "30.0–45.0 lb")
        #expect(try Self.dialed(Self.varied(weights: [35, 35, 35, 35]), .weight) == "35.0 lb")
        let plank = try WorkoutExercise.builtIn("Side plank") {
            $0.sets = 3
            $0.secondsBySet = SetValues(isVariable: true, values: [25, 30, 60])
        }
        #expect(Self.dialed(plank, .target) == "0m 25s, 0m 30s, 1m 0s per side")
    }

    @Test("A set's line reads its own number, in its ruler's shape")
    func setLine() throws {
        let row = try Self.varied(weights: [30, 37.5, 40])
        let shown = row.rounds.map {
            row.lineValue(of: .weight, round: $0, dialed: true, locale: Self.english)
        }
        #expect(shown == ["30.0", "37.5", "40.0"])
        #expect(row.lineValue(of: .target, round: 2, locale: Self.english) == "10")
    }

    @Test("Reps, time, and weight can differ from set to set; the sets and their rest can't")
    func whatCanVary() throws {
        let squat = try WorkoutExercise.builtIn("Goblet squat")
        #expect([PlanPart.sets, .target, .weight, .rest].filter(squat.canVary) == [
            .target,
            .weight,
        ])
    }
}
