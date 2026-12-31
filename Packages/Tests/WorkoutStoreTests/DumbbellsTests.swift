import Testing
@testable import WorkoutRules

@Suite("How many dumbbells a created exercise uses")
struct DumbbellsTests {
    private static func exercise(
        _ dumbbells: Dumbbells?,
        perSide: Bool = false,
        equipment: Set<Equipment> = [.dumbbells],
    ) -> Exercise {
        Exercise(created: CreatedExercise(
            name: "French press",
            muscleGroups: [.shoulders, .arms],
            equipment: equipment,
            isPerSide: perSide,
            dumbbells: dumbbells,
        ))
    }

    @Test("Until a number is chosen it reads as it did: one when per side, else two")
    func unset() {
        #expect(Self.exercise(nil).load == .pair)
        #expect(Self.exercise(nil).settings.dumbbellsHeld == .two)
        #expect(Self.exercise(nil, perSide: true).load == .single)
        #expect(Self.exercise(nil, perSide: true).settings.dumbbellsHeld == .one)
        #expect(Self.exercise(nil).settings.dumbbells == nil)
    }

    @Test("The number chosen wins, per side or not", arguments: [false, true])
    func chosen(perSide: Bool) {
        #expect(Self.exercise(.one, perSide: perSide).load == .single)
        #expect(Self.exercise(.two, perSide: perSide).load == .pair)
    }

    @Test("It is asked only where dumbbells hold the weight: a barbell beside them does instead")
    func asked() {
        func asks(_ equipment: Set<Equipment>) -> Bool {
            Self.exercise(.one, equipment: equipment).settings.weighsDumbbells(in: .builtIn)
        }
        #expect(asks([.dumbbells, .bench]))
        #expect(!asks([.dumbbells, .barbell]))
        #expect(!asks([.kettlebell]))
        #expect(Self.exercise(.one, equipment: [.dumbbells, .barbell]).load == .bar)
    }
}
