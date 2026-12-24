import Testing
@testable import WorkoutStore

/// Which unit an exercise weighs in: its equipment's own, else the app's.
@Suite("Equipment's own unit")
struct EquipmentUnitTests {
    private static let sandbag = CreatedEquipment(
        name: "Sandbag",
        property: .weight,
        weightUnit: .kilograms,
    )

    private static func unit(_ name: String, in list: ExerciseList) throws -> WeightUnit? {
        try #require(list.exercise(id: Exercise.builtIn(named: name).id)).weightUnit
    }

    @Test("Every exercise takes the app's unit, but those whose piece has its own")
    func override() throws {
        let list = ExerciseList(created: [], equipment: EquipmentList(
            builtInUnits: [.kettlebell: .kilograms],
            appWeightUnit: .pounds,
        ))
        #expect(try Self.unit("Barbell bench press", in: list) == .pounds)
        let bells = list.all.filter { $0.equipment.contains(.kettlebell) && $0.load == .single }
        #expect(!bells.isEmpty)
        #expect(bells.allSatisfy { $0.weightUnit == .kilograms })

        let turned = list.weighing(in: .kilograms).weighing(.barbell, in: .pounds)
        #expect(try Self.unit("Barbell bench press", in: turned) == .pounds)
        #expect(try Self.unit("Biceps curl", in: turned) == .kilograms)
        let cleared = turned.weighing(.barbell, in: nil)
        #expect(try Self.unit("Barbell bench press", in: cleared) == .kilograms)
    }

    @Test("With several pieces, the one that holds the weight decides")
    func loadPiece() {
        let list = EquipmentList(
            created: [Self.sandbag],
            builtInUnits: [.bench: .kilograms],
            appWeightUnit: .pounds,
        )
        #expect(list.weightUnit(of: [.barbell, .bench]) == .pounds)
        #expect(list.weightUnit(of: [.barbell, Self.sandbag.id]) == .pounds)
        #expect(list.weightUnit(of: [Self.sandbag.id]) == .kilograms)
        #expect(list.weightUnit(of: []) == .pounds)
    }

    @Test("Only a piece an exercise can hold its weight in has a unit")
    func holdsWeight() {
        let blocks = CreatedEquipment(name: "Blocks")
        let list = EquipmentList(created: [Self.sandbag, blocks])
        let holding = list.all.filter(list.holdsWeight)
        #expect(Set(holding)
            == [.barbell, .dumbbells, .kettlebell, .medicineBall, Self.sandbag.id])
    }

    @Test("The units stay through a piece added and one deleted")
    func kept() {
        let list = EquipmentList(
            builtInUnits: [.kettlebell: .kilograms],
            appWeightUnit: .pounds,
        ).adding(Self.sandbag)
        #expect(list.ownWeightUnit(of: Self.sandbag.id) == .kilograms)
        let removed = list.removing(Self.sandbag.id)
        #expect(removed.ownWeightUnit(of: .kettlebell) == .kilograms)
        #expect(removed.appWeightUnit == .pounds)
    }
}
