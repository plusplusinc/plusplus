import Foundation
import Testing
@testable import WorkoutStore

@Suite("Exercises")
struct ExerciseTests {
    @Test("There are 191 built-in exercises with unique ids and names")
    func builtInCount() {
        let all = Exercise.builtIn
        #expect(all.count == 191)
        #expect(Set(all.map(\.id)).count == all.count)
        #expect(Set(all.map(\.name)).count == all.count)
    }

    @Test("Every built-in's id is its name in lowercase with hyphens")
    func idsFollowNames() {
        for exercise in Exercise.builtIn {
            let slug = exercise.name.lowercased()
                .replacing("\u{2019}", with: "")
                .split { !$0.isLetter && !$0.isNumber }
                .joined(separator: "-")
            #expect(exercise.id == slug)
        }
    }

    @Test("Every piece of equipment is one some built-in uses")
    func everyPieceIsUsed() {
        #expect(Exercise.builtIn.equipment == Set(Equipment.builtIn))
    }

    @Test("Every built-in has the spec's name and equipment line, and nothing else is built in")
    func builtInList() {
        let expected = Self.expectedList
        let actual = Exercise.builtIn.map { "\($0.name) | \($0.equipmentLine ?? "-")" }
        #expect(actual == expected.map { "\($0.0) | \($0.1 ?? "-")" })
    }

    @Test("Every built-in works at least one muscle first, and never one muscle both ways")
    func builtInTags() {
        for exercise in Exercise.builtIn {
            #expect(!exercise.tags.primary.isEmpty, "\(exercise.name)")
            let tags = exercise.tags
            #expect(tags.primary.isDisjoint(with: tags.secondary), "\(exercise.name)")
        }
        #expect(Exercise.builtIn.count { $0.tags.kind == .balance } == 1)
        #expect(Exercise.builtIn.count { $0.tags.kind == .conditioning } == 16)
    }

    @Test("Built-ins are sorted A to Z")
    func builtInSorted() {
        let names = Exercise.builtIn.map(\.name)
        #expect(names == names.sorted { $0.localizedStandardCompare($1) == .orderedAscending })
        #expect(names.first == "Ab wheel rollout")
        #expect(names.last == "Wrist curl")
    }

    @Test("Bodyweight exercises have no equipment line")
    func bodyweightHasNoLine() throws {
        for name in ["Push-up", "Plank", "Child\u{2019}s pose", "Glute bridge"] {
            #expect(try Exercise.builtIn(named: name).equipmentLine == nil)
        }
        let bodyweight = Set(Exercise.builtIn.filter(\.equipment.isEmpty).map(\.name))
        #expect(bodyweight == [
            "Push-up", "Glute bridge", "Plank", "Side plank", "Dead bug",
            "Kneeling hip flexor stretch", "Hamstring stretch", "Pigeon stretch", "Calf stretch",
            "Child\u{2019}s pose", "Cat-cow", "World\u{2019}s greatest stretch",
            "Thoracic rotation",
            "Doorway chest stretch", "Cross-body shoulder stretch",
            "Bodyweight squat", "Inchworm", "Jumping jacks", "Burpee", "Mountain climber",
            "Forward arm circles", "Backward arm circles", "Running", "Walking", "Crunch",
            "Lying leg raise", "Knee push-up", "Diamond push-up", "Pike push-up",
            "Single-leg glute bridge",
            "Bodyweight lunge", "Pistol squat", "Nordic curl", "Bodyweight calf raise", "Wall sit",
            "Sit-up", "Bicycle crunch", "Russian twist", "Hollow hold", "Bird dog", "Quad stretch",
            "Butterfly stretch", "Deep squat hold", "Hip switch", "Ankle rock", "Downward dog",
            "Spinal twist",
        ])
    }

    @Test(
        "Equipment lines follow the spec",
        arguments: [
            ("Dumbbell bench press", "Bench, dumbbells"),
            ("Barbell bench press", "Barbell, bench"),
            ("Goblet squat", "Kettlebell"),
            ("Dead hang", "Pull-up bar"),
            ("Balance board hold", "Balance board"),
            ("Face pull", "Band"),
        ],
    )
    func equipmentLines(name: String, line: String) throws {
        #expect(try Exercise.builtIn(named: name).equipmentLine == line)
    }

    @Test("An equipment line orders by name, capitalizing only the first")
    func lineOrder() {
        let tags = ExerciseTags(.push, [.chest])
        let plan = ExercisePlan(sets: 3, target: .reps(10))
        #expect(Exercise(
            id: "a",
            name: "A",
            muscleGroups: [.chest],
            equipment: [.bench, .dumbbells],
            plan: plan,
            tags: tags,
        ).equipmentLine == "Bench, dumbbells")
        #expect(Exercise(
            id: "b",
            name: "B",
            muscleGroups: [.chest],
            equipment: [.rings, .band, .kettlebell],
            plan: plan,
            tags: tags,
        ).equipmentLine == "Band, kettlebell, rings")
    }

    @Test("Every equipment has a display name")
    func equipmentNames() {
        #expect(EquipmentList.builtIn.names(of: Equipment.builtIn) == [
            "Ab wheel", "Back extension bench", "Balance board", "Band", "Barbell", "Bench",
            "Bicycle",
            "Cable machine", "Dip bars",
            "Dip belt", "Dumbbells", "Elliptical", "Exercise bike", "EZ bar", "Jump rope",
            "Kettlebell",
            "Landmine", "Medicine ball", "Plyo box", "Pull-up bar", "Rack", "Rings",
            "Rowing machine", "Smith machine", "Stair climber", "Trap bar", "Treadmill",
            "Weight machine",
            "Weight vest",
        ])
    }

    @Test("Search is case-insensitive and matches anywhere in the name")
    func searchMatches() {
        let presses = Exercise.builtIn.matching("PRESS").map(\.name)
        #expect(presses == Exercise.builtIn.matching("press").map(\.name))
        #expect(Set(presses).isSuperset(of: ["Barbell bench press", "Pallof press"]))
        #expect(Exercise.builtIn.matching("squat").map(\.name) == [
            "Band squat", "Barbell back squat", "Barbell front squat", "Belt squat",
            "Bodyweight squat",
            "Bulgarian split squat", "Deep squat hold", "Dumbbell goblet squat", "Goblet squat",
            "Hack squat", "Pistol squat", "Smith machine squat", "Split squat",
        ])
    }

    @Test("An empty or blank query matches everything")
    func emptyQuery() {
        #expect(Exercise.builtIn.matching("") == Exercise.builtIn)
        #expect(Exercise.builtIn.matching("  ") == Exercise.builtIn)
    }

    @Test("A query with no match finds nothing")
    func noMatch() {
        #expect(Exercise.builtIn.matching("zzz").isEmpty)
    }

    @Test("Search ignores spaces, hyphens, and apostrophes of either kind")
    func punctuation() {
        for query in ["pullup", "pull up", "PULL-UP", "Pull\u{2010}up"] {
            #expect(Exercise.builtIn.matching(query).map(\.name)
                == ["Band-assisted pull-up", "Pull-up", "Weighted pull-up"])
        }
        #expect(Exercise.builtIn.matching("push up").map(\.name) == [
            "Decline push-up", "Diamond push-up", "Incline push-up", "Knee push-up",
            "Pike push-up", "Push-up", "Ring push-up", "Weighted push-up",
        ])
        for query in ["farmer's", "farmer\u{2019}s", "farmers", "FARMERS CARRY"] {
            #expect(Exercise.builtIn.matching(query).map(\.name) == ["Farmer\u{2019}s carry"])
        }
    }

    @Test("A query of only punctuation matches everything, as a blank one does")
    func punctuationOnly() {
        #expect(Exercise.builtIn.matching(" - ") == Exercise.builtIn)
    }

    @Test("Each workout exercise is its own instance")
    func duplicateInstances() throws {
        let squat = try Exercise.builtIn(named: "Goblet squat")
        let first = WorkoutExercise(exercise: squat, weightUnit: .pounds)
        let second = WorkoutExercise(exercise: squat, weightUnit: .pounds)
        #expect(first.id != second.id)
    }
}
