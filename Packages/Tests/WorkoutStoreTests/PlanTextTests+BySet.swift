import Foundation
import Testing
@testable import WorkoutStore

/// How a plan reads where its sets differ.
extension PlanTextTests {
    private static let english = Locale(identifier: "en_US")

    private static func row(
        _ name: String,
        reps: [Int]? = nil,
        seconds: [Int]? = nil,
        weights: [Double]? = nil,
    ) throws -> WorkoutExercise {
        try WorkoutExercise.builtIn(name) {
            $0.sets = reps?.count ?? seconds?.count ?? weights?.count ?? $0.sets
            $0.repsBySet = SetValues(isVariable: reps != nil, values: reps ?? [])
            $0.secondsBySet = SetValues(isVariable: seconds != nil, values: seconds ?? [])
            $0.weightBySet = SetValues(isVariable: weights != nil, values: weights ?? [])
        }
    }

    /// The row's line, its spoken line, and the Watch's.
    private static func lines(_ row: WorkoutExercise) -> [String] {
        [
            row.detailParts(locale: english).joined(separator: " · "),
            row.spokenDetail(locale: english),
            row.compactPlan(locale: english),
        ].map { $0.replacing("\u{00A0}", with: " ").replacing("\u{2060}", with: "") }
    }

    @Test("Each set's number, listed; the Watch, their range")
    func listed() throws {
        #expect(try Self.lines(Self.row("Goblet squat", reps: [12, 10, 8], weights: [30, 35, 40]))
            == [
                "12, 10, 8 reps · 30, 35, 40 lb",
                "3 sets: 12, 10, and 8 reps; 30, 35, and 40 pounds",
                "3 × 8–12 × 30–40 lb",
            ])
        #expect(try Self.lines(Self.row("Biceps curl", weights: [27.5, 25])) == [
            "2 × 12 reps · 27.5, 25 lb/side",
            "2 sets of 12 reps; 27.5 and 25 pounds per side",
            "2 × 12 × 25–27.5 lb/side",
        ])
        #expect(try Self.lines(Self.row("Side plank", seconds: [30, 45, 60])) == [
            "30s, 45s, 1m per side",
            "3 sets: 30 seconds, 45 seconds, and 1 minute per side",
            "3 × 30s–1m/side",
        ])
    }

    @Test("Past five sets, the count and their range")
    func range() throws {
        #expect(try Self.lines(Self.row(
            "Goblet squat",
            reps: [12, 12, 10, 10, 8, 6],
            weights: [30, 35, 40, 45, 50, 45],
        )) == [
            "6 × 6–12 reps · 30–50 lb",
            "6 sets: 6 to 12 reps; 30 to 50 pounds",
            "6 × 6–12 × 30–50 lb",
        ])
    }

    @Test("Variable with every set alike reads as Constant at that number")
    func alike() throws {
        #expect(try Self.lines(Self.row("Goblet squat", reps: [8, 8, 8])) == [
            "3 × 8 reps · 35 lb",
            "3 sets of 8 reps, 35 pounds",
            "3 × 8 × 35 lb",
        ])
    }
}
