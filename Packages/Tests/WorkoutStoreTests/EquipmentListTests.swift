import Foundation
import Testing
@testable import WorkoutStore

extension Exercise {
    /// The equipment as a line among the built-ins alone, as most tests read it.
    var equipmentLine: String? {
        EquipmentList.builtIn.line(of: equipment)
    }
}

/// The list of every piece of equipment: its order, its names, and what Create offers.
struct EquipmentListTests {
    static let blocks = CreatedEquipment(
        id: Equipment(rawValue: "equipment:blocks"),
        name: "Blocks",
        createdAt: Date(timeIntervalSince1970: 1),
    )
    static let trx = CreatedEquipment(
        id: Equipment(rawValue: "equipment:trx"),
        name: "TRX",
        createdAt: Date(timeIntervalSince1970: 2),
    )
    static let list = EquipmentList(created: [trx, blocks])

    @Test("Built-ins and created pieces list together by name, whatever its case")
    func order() {
        let lower = CreatedEquipment(
            id: Equipment(rawValue: "equipment:ab-wheel"),
            name: "ab wheel",
            createdAt: Date(timeIntervalSince1970: 3),
        )
        let list = Self.list.adding(lower)
        #expect(list.all == [
            lower.id, .abWheel, .backExtensionBench, .balanceBoard, .band, .barbell, .bench,
            .bicycle, Self.blocks.id,
            .cableMachine, .dipBars, .dipBelt, .dumbbells, .elliptical, .exerciseBike, .ezBar,
            .jumpRope, .kettlebell,
            .landmine, .medicineBall, .plyoBox, .pullUpBar, .rack, .rings, .rowingMachine,
            .smithMachine, .stairClimber, .trapBar, .treadmill, Self.trx.id, .weightMachine,
            .weightVest,
        ])
        #expect(list.choices.first == EquipmentChoice.none)
        #expect(list.choices.last == .piece(.weightVest))
    }

    @Test("Numbers in names list by their value, as exercises do: Band 2 before Band 10")
    func numberOrder() {
        let pieces = [10, 2].map { number in
            CreatedEquipment(
                id: Equipment(rawValue: "equipment:band-\(number)"),
                name: "Band \(number)",
                createdAt: Date(timeIntervalSince1970: TimeInterval(number)),
            )
        }
        let named = EquipmentList(created: pieces).all.compactMap { piece in
            pieces.first { $0.id == piece }?.name
        }
        #expect(named == ["Band 2", "Band 10"])
    }

    @Test("Two pieces stored under names the rule judges the same can each keep their name")
    func twinPiecesKeepNames() {
        let pieces = ["Curl ❤️", "Curl ☀️"].enumerated().map { index, name in
            CreatedEquipment(
                id: Equipment(rawValue: "equipment:twin-\(index)"),
                name: name,
                createdAt: Date(timeIntervalSince1970: TimeInterval(index)),
            )
        }
        let list = EquipmentList(created: pieces)
        for piece in pieces {
            #expect(list.canName(piece.name, besides: piece.id))
        }
        #expect(!list.canName(pieces[1].name, besides: pieces[0].id))
    }

    @Test("A line lowercases built-ins after the first and keeps a created name's capitals")
    func line() {
        #expect(Self.list.line(of: [.bench, .dumbbells]) == "Bench, dumbbells")
        #expect(Self.list.line(of: [.bench, .ezBar]) == "Bench, EZ bar")
        #expect(Self.list.line(of: [.bench, .smithMachine]) == "Bench, Smith machine")
        #expect(Self.list.line(of: [Self.trx.id, .dumbbells]) == "Dumbbells, TRX")
        #expect(Self.list.line(of: [Self.blocks.id]) == "Blocks")
        // A piece the list doesn't have is left out.
        #expect(Self.list.line(of: [Equipment(rawValue: "equipment:gone")]) == nil)
    }

    @Test("Names clash by the exercises' folding, and a rename may keep its own name")
    func names() {
        #expect(Self.list.hasPiece(named: "blocks"))
        #expect(Self.list.hasPiece(named: "pull up bar"))
        #expect(!Self.list.hasPiece(named: "Block"))
        #expect(!Self.list.hasPiece(named: "BLOCKS", besides: Self.blocks.id))
        #expect(Self.list.createName(for: " ") == nil)
        #expect(Self.list.createName(for: " dowel ") == "Dowel")
        #expect(Self.list.createName(for: "Pull-up bar") == nil)
    }

    @Test("Search finds a created piece by part of its name")
    func matching() {
        #expect(Self.list.matching("block") == [Self.blocks.id])
        #expect(Self.list.matching("") == Self.list.all)
    }

    @Test("A stored line keeps built-ins in shipped order, then created ids")
    func stored() {
        let pieces: Set<Equipment> = [Self.trx.id, .bench, .dumbbells, Self.blocks.id]
        #expect(pieces.stored == "dumbbells,bench,equipment:blocks,equipment:trx")
        #expect(Set<Equipment>(stored: pieces.stored) == pieces)
        #expect(Set<Equipment>([.bench, .dumbbells]).stored == "dumbbells,bench")
    }

    @Test("An exercise of created pieces alone holds no weight; a built-in given one keeps its own")
    func load() throws {
        let created = CreatedExercise(
            name: "Hip flexor stretch",
            muscleGroups: [.legs],
            equipment: [Self.blocks.id],
        )
        #expect(Exercise(created: created).load == nil)
        let press = try #require(Exercise.builtIn(id: "dumbbell-bench-press"))
        var settings = press.settings
        settings.equipment.insert(Self.blocks.id)
        let exercises = ExerciseList(
            created: [],
            customizations: [Customization(of: press, to: settings)],
            equipment: Self.list,
        )
        let customized = try #require(exercises.exercise(id: press.id))
        #expect(customized.load == press.load)
        #expect(customized.equipment.contains(Self.blocks.id))
    }

    @Test(
        "Exercises leave out a piece the list lacks; equipment only of those reads as shipped",
    )
    func unknownPieces() throws {
        let gone = Equipment(rawValue: "equipment:gone")
        let created = CreatedExercise(
            name: "Dowel pass-through",
            muscleGroups: [.shoulders],
            equipment: [gone, .band],
        )
        let press = try #require(Exercise.builtIn(id: "dumbbell-bench-press"))
        var settings = press.settings
        settings.equipment = [gone]
        let exercises = ExerciseList(
            created: [created],
            customizations: [Customization(of: press, to: settings)],
            equipment: Self.list,
        )
        #expect(exercises.exercise(id: created.id)?.equipment == [.band])
        #expect(exercises.exercise(id: press.id)?.equipment == press.equipment)
    }

    @Test("A save keeps the pieces the list lacks: as stored when unchanged, beside a change")
    func savingKeepsUnknownPieces() throws {
        let gone = Equipment(rawValue: "equipment:gone")
        let created = CreatedExercise(
            name: "Dowel pass-through",
            muscleGroups: [.shoulders],
            equipment: [gone, .band],
        )
        let press = try #require(Exercise.builtIn(id: "dumbbell-bench-press"))
        var pressSettings = press.settings
        pressSettings.equipment = [gone]
        let exercises = ExerciseList(
            created: [created],
            customizations: [Customization(of: press, to: pressSettings)],
            equipment: Self.list,
        )
        var read = try #require(exercises.exercise(id: created.id)).settings
        read.muscleGroups = [.back]
        #expect(exercises.keepingUnlisted(read, of: created.id).equipment == [gone, .band])
        read.equipment = [.dumbbells]
        #expect(exercises.keepingUnlisted(read, of: created.id).equipment == [gone, .dumbbells])
        // Read as shipped, the built-in keeps its own pieces in place of the shipped ones.
        var shipped = try #require(exercises.exercise(id: press.id)).settings
        shipped.isPerSide.toggle()
        #expect(exercises.keepingUnlisted(shipped, of: press.id).equipment == [gone])
        // One never customized stays as given.
        let squat = try #require(Exercise.builtIn(id: "goblet-squat"))
        #expect(exercises.keepingUnlisted(squat.settings, of: squat.id) == squat.settings)
    }

    @Test("Removing a piece takes it off every exercise, a customization left as shipped going")
    func removing() throws {
        let created = CreatedExercise(
            name: "Dowel pass-through",
            muscleGroups: [.shoulders],
            equipment: [Self.blocks.id, .band],
        )
        let press = try #require(Exercise.builtIn(id: "dumbbell-bench-press"))
        var settings = press.settings
        settings.equipment.insert(Self.blocks.id)
        let exercises = ExerciseList(
            created: [created],
            customizations: [Customization(of: press, to: settings)],
            equipment: Self.list,
        )
        #expect(exercises.exercises(using: Self.blocks.id).count == 2)
        let removed = exercises.removingEquipment(Self.blocks.id)
        #expect(removed.exercises(using: Self.blocks.id).isEmpty)
        #expect(removed.created(id: created.id)?.equipment == [.band])
        #expect(removed.customization(id: press.id) == nil)
        #expect(!removed.equipment.contains(Self.blocks.id))
    }

    @Test("A filter drops a deleted piece and keeps the rest")
    func pruned() {
        let filter = ExerciseFilter(equipment: [.none, .piece(.bench), .piece(Self.blocks.id)])
        let list = Self.list.removing(Self.blocks.id)
        #expect(filter.pruned(to: list).equipment == [.none, .piece(.bench)])
        let workouts = WorkoutFilter(equipment: [.piece(Self.trx.id)])
        #expect(workouts.pruned(to: list) == workouts)
        #expect(workouts.pruned(to: .builtIn).equipment.isEmpty)
    }

    @Test("A created piece is a filter's choice, and heads an Also needs section")
    func filtering() {
        let dowel = CreatedExercise(
            name: "Dowel pass-through",
            muscleGroups: [.shoulders],
            equipment: [Self.blocks.id],
        )
        let exercises = ExerciseList(created: [dowel], equipment: Self.list)
        let withBlocks = exercises.filtered(
            by: ExerciseFilter(equipment: [.piece(Self.blocks.id)]),
            matching: "Dowel",
        )
        #expect(withBlocks.matches.map(\.id) == [dowel.id])
        let both = CreatedExercise(
            name: "Blocks and dumbbells",
            muscleGroups: [.legs],
            equipment: [Self.blocks.id, .dumbbells],
        )
        let shortOne = ExerciseList(created: [both], equipment: Self.list).filtered(
            by: ExerciseFilter(equipment: [.piece(.dumbbells)]),
            matching: "Blocks and",
        )
        #expect(shortOne.matches.isEmpty)
        #expect(shortOne.alsoNeeds.map(\.piece) == [Self.blocks.id])
        #expect(Self.list.needed(Self.blocks.id) == "Blocks")
    }
}
