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
}
