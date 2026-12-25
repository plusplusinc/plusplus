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

    @Test("Every exercise the plans were written for is still built in")
    func fixedExercises() {
        #expect(PlanFixture.exercises.count == PlanFixture.ids.count)
    }

    /// The plans above read against a fixed list; this holds the reader to today's. A built-in
    /// added since may take a line, and nothing else about the line may change.
    @Test(
        "An added built-in only takes lines that name it",
        arguments: PlanFixture.written + PlanFixture.found,
    )
    func addedExercises(plan: PlanFixture) {
        let before = plan.read(finding: PlanFixture.exercises)
        let now = plan.read(finding: ExerciseList.builtIn.all)
        #expect(now.workouts.map(\.name) == before.workouts.map(\.name))
        #expect(now.leftOut == before.leftOut)
        let rows = now.workouts.flatMap(\.rows)
        let rowsBefore = before.workouts.flatMap(\.rows)
        #expect(rows.map(\.text) == rowsBefore.map(\.text))
        for (row, old) in zip(rows, rowsBefore) where row.exerciseName != old.exerciseName {
            #expect(!PlanFixture.ids.contains(row.row.exercise.id), "\(row.text)")
            #expect(row.created == nil, "\(row.text)")
            #expect(row.row.plan.sets == old.row.plan.sets, "\(row.text)")
            if !old.notices.contains(.usualAmount) {
                #expect(row.row.plan.target == old.row.plan.target, "\(row.text)")
            }
        }
    }

    @Test("An exercise's own name finds it, though people mean another by it")
    func ownName() {
        let mine = CreatedExercise(name: "Shoulder press", muscleGroups: [.shoulders])
        let list = ExerciseList(created: [mine])
        let plan = PlanReader(exercises: list, unit: .pounds).plan(from: "Shoulder press 3x8")
        let row = plan.workouts.first?.rows.first
        #expect(row?.row.exercise.id == mine.id)
        #expect(row?.needsCheck == false)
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
        PlanReader(finding: PlanFixture.exercises, unit: unit).plan(from: text)
    }

    private func row(_ text: String) -> PastedRow? {
        read(text).workouts.first?.rows.first
    }
}
