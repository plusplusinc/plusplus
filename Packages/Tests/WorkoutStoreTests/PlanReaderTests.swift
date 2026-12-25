import Foundation
import Testing
@testable import WorkoutStore

struct PlanReaderTests {
    @Test("A plan written in any of the usual ways reads right", arguments: PlanFixture.written)
    func written(plan: PlanFixture) {
        #expect(PlanScore(plan).actual == plan.expected)
    }

    @Test(
        "Whatever a found plan's reading gets wrong asks for a look",
        arguments: PlanFixture.found,
    )
    func found(plan: PlanFixture) {
        #expect(PlanScore(plan).quietlyWrong == [])
    }

    @Test("Nearly every line of the found plans reads right")
    func foundAsAWhole() {
        let scores = PlanFixture.found.map(PlanScore.init)
        let right = scores.map(\.right).reduce(0, +)
        let expected = scores.map(\.expected).reduce(0, +)
        #expect(Double(right) >= Double(expected) * 0.9, "\(right) of \(expected)")
    }

    @Test("Every line comes out as an exercise, a line left out, or part of one that did")
    func nothingLost() {
        let plan = read("""
        Push day
        Bench press 3x5
        Felt great about this one!
        Finish with a 10-min AMRAP of burpees
        """)
        #expect(plan.workouts.map(\.name) == ["Push day"])
        #expect(plan.workouts.first?.rows.map(\.text) == ["Bench press 3x5"])
        #expect(plan.leftOut.map(\.line) == [3, 4])
        #expect(plan.leftOut.map(\.reason) == [.talk, .unsupported])
    }

    @Test("A name that covers more than one exercise says which was chosen")
    func likelyName() {
        #expect(row("Bench 3x5 @ 135 lb")?.notices.contains(.likelyName(said: "Bench")) == true)
        #expect(row("Barbell bench press 3x5 @ 135 lb")?.needsCheck == false)
    }

    @Test("A name nothing here has is a new exercise, never part of another's")
    func newExercise() {
        let row = row("Leg press 3x10 @ 180 lb")
        #expect(row?.created?.name == "Leg press")
        #expect(row?.notices.contains(.newExercise) == true)
    }

    @Test("A range keeps its low end and says the whole")
    func range() {
        let row = row("Goblet squat 3 x 8-12 @ 50 lb")
        #expect(row?.row.plan.target == .reps(8))
        #expect(row?.notices.contains(.range(low: 8, high: 12, .target)) == true)
    }

    @Test("A weight with no unit takes the app's, and the plan says so")
    func assumedUnit() {
        #expect(read("Goblet squat 3x8 @ 24", unit: .kilograms).assumedUnit == .kilograms)
        #expect(read("Goblet squat 3x8 @ 24 kg", unit: .pounds).assumedUnit == nil)
    }

    @Test("A weight an exercise has no place for is said, not dropped")
    func weightLeftOut() {
        #expect(row("Pull-up 3x5 @ 25 lb")?.needsCheck == true)
    }

    @Test("Odd text reads as nothing rather than failing", arguments: [
        "", "\n", ":", "|", "|\n|", "\t", "3x", "5-3-1-", "@", "rest", "Bench 0x0", "Row a/",
        "999999999999999999999 x 99999999999999999999", "Bench 3x5 @ 9999999999999999999999 kg",
    ])
    func oddText(text: String) {
        let plan = read(text)
        #expect(plan.workouts.flatMap(\.rows).allSatisfy { $0.row.plan.sets > 0 })
    }

    private func read(_ text: String, unit: WeightUnit = .pounds) -> PastedPlan {
        PlanReader(unit: unit).plan(from: text)
    }

    private func row(_ text: String) -> PastedRow? {
        read(text).workouts.first?.rows.first
    }
}
