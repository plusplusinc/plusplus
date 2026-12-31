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

    @Test("Customize's Equipment reads one dumbbell where a set takes one, its place kept")
    func line() {
        func line(
            _ dumbbells: Dumbbells?,
            perSide: Bool = false,
            _ equipment: Set<Equipment> = [.dumbbells],
        ) -> String? {
            Self.exercise(dumbbells, perSide: perSide, equipment: equipment)
                .settings.createdEquipmentLine(in: .builtIn)
        }
        #expect(line(.one) == "One dumbbell")
        #expect(line(.one, [.dumbbells, .bench]) == "Bench, one dumbbell")
        #expect(line(.one, [.dumbbells, .rings]) == "One dumbbell, rings")
        #expect(line(.two) == "Dumbbells")
        #expect(line(.two, perSide: true, [.dumbbells, .bench]) == "Bench, dumbbells")
        // Not chosen, it reads what the exercise counts as.
        #expect(line(nil) == "Dumbbells")
        #expect(line(nil, perSide: true) == "One dumbbell")
        // A number kept from before the dumbbells went, or a barbell took the weight, says nothing.
        #expect(line(.one, [.bench]) == "Bench")
        #expect(line(.one, [.dumbbells, .barbell]) == "Barbell, dumbbells")
        #expect(line(.one, []) == nil)
    }

    @Test("Looking changes nothing: only a number picked is kept, even the one it counted as")
    func kept() {
        var settings = Self.exercise(nil).settings
        let before = settings
        _ = settings.dumbbellsHeld
        #expect(settings == before)
        settings.dumbbellsHeld = .two
        #expect(settings != before)
        settings.isPerSide = true
        #expect(settings.dumbbellsHeld == .two)
    }
}
