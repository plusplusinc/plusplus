import Testing
@testable import WorkoutStore

/// What a piece of someone's own with weight gives the exercises that use it.
@Suite("Own equipment's weight")
struct OwnEquipmentLoadTests {
    private static let sandbag = CreatedEquipment(name: "Sandbag", property: .weight)
    private static let blocks = CreatedEquipment(name: "Blocks")
    private static let list = EquipmentList(created: [sandbag, blocks])

    private static func carry(_ equipment: Set<Equipment>) -> CreatedExercise {
        CreatedExercise(name: "Carry", muscleGroups: [.legs], equipment: equipment)
    }

    private static func exercise(_ equipment: Set<Equipment>) -> Exercise {
        Exercise(created: carry(equipment), equipment: list)
    }

    @Test("A piece with weight holds one, from a step; a built-in loaded piece wins")
    func created() {
        let sandbag = Self.sandbag.id
        #expect(Self.exercise([sandbag]).load == .single)
        #expect(Self.exercise([sandbag]).startingWeight(in: .pounds) == Weight(5, .pounds))
        #expect(Self.exercise([sandbag]).startingWeight(in: .kilograms) == Weight(2, .kilograms))
        #expect(Self.exercise([Self.blocks.id]).load == nil)
        #expect(Self.exercise([sandbag, .barbell]).load == .bar)
        #expect(Self.exercise([sandbag, .dumbbells]).load == .pair)
        let kettlebell = Self.exercise([sandbag, .kettlebell])
        #expect(kettlebell.startingWeight(in: .pounds) == Weight(20, .pounds))
    }

    @Test("A built-in with no weight, given a piece with weight, holds one")
    func customized() throws {
        let shipped = try #require(Exercise.builtIn
            .first { $0.load == nil && $0.equipment.isEmpty })
        var settings = shipped.settings
        settings.equipment = [Self.sandbag.id]
        let customized = Exercise(
            builtIn: shipped,
            customized: Customization(of: shipped, to: settings),
            equipment: Self.list,
        )
        #expect(customized.load == .single)
    }

    @Test("The list with the piece's weight turned off holds none for its exercises")
    func turnedOff() {
        let carry = Self.carry([Self.sandbag.id])
        let exercises = ExerciseList(created: [carry], equipment: Self.list)
        #expect(exercises.exercise(id: carry.id)?.load == .single)
        var unweighted = Self.sandbag
        unweighted.property = nil
        #expect(exercises.addingEquipment(unweighted).exercise(id: carry.id)?.load == nil)
    }
}
