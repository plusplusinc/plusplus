import Testing
@testable import WorkoutStore

/// An edit made over a copy of a plan, as a ruler's drag in a sheet is, landing on the plan as
/// it stands (`ExercisePlan.merging(_:since:)`).
@Suite("Plan merge")
struct PlanMergeTests {
    private static let base = ExercisePlan(
        sets: 3,
        target: .reps(5),
        weight: Weight(45, .pounds),
        rest: .neverSet,
    )

    @Test("What the edit changed lands; what changed meanwhile stays")
    func keepsAChangeMadeMeanwhile() {
        var edited = Self.base
        edited.weight = Weight(95, .pounds)
        var meanwhile = Self.base
        meanwhile.sets = 4
        let merged = meanwhile.merging(edited, since: Self.base)
        #expect(merged.weight == Weight(95, .pounds))
        #expect(merged.sets == 4)
    }

    @Test("A rest dragged with Auto on lands set by hand")
    func restSetByHandLands() {
        var edited = Self.base
        edited.rest = .byHand(seconds: 120)
        #expect(Self.base.merging(edited, since: Self.base).rest == .byHand(seconds: 120))
    }

    @Test("An edit that changed nothing leaves the plan as it stands")
    func unchangedEditLeavesThePlan() {
        var meanwhile = Self.base
        meanwhile.target = .reps(8)
        #expect(meanwhile.merging(Self.base, since: Self.base) == meanwhile)
    }

    @Test("Of a finished exercise's sets, the edited one lands, and one changed meanwhile stays")
    func setsMerge() throws {
        let row = try WorkoutExercise.builtIn("Barbell bench press")
        let base = (0 ..< 3).map {
            EditableSet(id: PlannedSet(row: row.id, round: $0, side: nil), row: row)
        }
        var edited = base
        edited[0].row.plan.target = .reps(6)
        var meanwhile = base
        meanwhile[0].row.plan.weight = Weight(95, .pounds)
        meanwhile[1].row.plan.target = .reps(4)
        meanwhile.removeLast()
        var expected = meanwhile
        expected[0].row.plan.target = .reps(6)
        #expect(meanwhile.merging(edited, since: base) == expected)
    }
}
