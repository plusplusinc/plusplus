import Foundation
import Testing
@testable import WorkoutRules

@Suite("Exercises")
struct ExerciseTests {
    /// The slice's list, A to Z, with the line each row shows; nil is bodyweight, no line.
    private static let expectedList: [(String, String?)] = [
        ("Arm circles backward", nil),
        ("Arm circles forward", nil),
        ("Balance board hold", "Balance board"),
        ("Band external rotation", "Band"),
        ("Band internal rotation", "Band"),
        ("Band pull-apart", "Band"),
        ("Band shoulder dislocate", "Band"),
        ("Barbell back squat", "Barbell"),
        ("Barbell bench press", "Barbell, bench"),
        ("Barbell deadlift", "Barbell"),
        ("Barbell overhead press", "Barbell"),
        ("Barbell row", "Barbell"),
        ("Biceps curl", "Dumbbells"),
        ("Bodyweight squat", nil),
        ("Bulgarian split squat", "Bench, dumbbells"),
        ("Burpee", nil),
        ("Calf raise", "Dumbbells"),
        ("Calf stretch", nil),
        ("Cat-cow", nil),
        ("Child\u{2019}s pose", nil),
        ("Chin-up", "Pull-up bar"),
        ("Cross-body shoulder stretch", nil),
        ("Cycling", "Bicycle"),
        ("Dead bug", nil),
        ("Dead hang", "Pull-up bar"),
        ("Decline push-up", "Bench"),
        ("Doorway chest stretch", nil),
        ("Dumbbell bench press", "Bench, dumbbells"),
        ("Dumbbell row", "Bench, dumbbells"),
        ("Face pull", "Band"),
        ("Farmer\u{2019}s carry", "Dumbbells"),
        ("Glute bridge", nil),
        ("Goblet squat", "Kettlebell"),
        ("Hammer curl", "Dumbbells"),
        ("Hamstring stretch", nil),
        ("Hanging knee raise", "Pull-up bar"),
        ("Inchworm", nil),
        ("Incline dumbbell press", "Bench, dumbbells"),
        ("Incline push-up", "Bench"),
        ("Incline reverse fly", "Bench, dumbbells"),
        ("Inverted row", "Rings"),
        ("Jump rope", "Jump rope"),
        ("Jumping jacks", nil),
        ("Kettlebell swing", "Kettlebell"),
        ("Kneeling hip flexor stretch", nil),
        ("Lateral raise", "Dumbbells"),
        ("Medicine ball toss", "Medicine ball"),
        ("Mountain climber", nil),
        ("Overhead press", "Dumbbells"),
        ("Pallof press", "Band"),
        ("Pigeon stretch", nil),
        ("Plank", nil),
        ("Pull-up", "Pull-up bar"),
        ("Push-up", nil),
        ("Reverse lunge", "Dumbbells"),
        ("Ring dip", "Rings"),
        ("Ring push-up", "Rings"),
        ("Romanian deadlift", "Dumbbells"),
        ("Rowing", "Rowing machine"),
        ("Running", nil),
        ("Side plank", nil),
        ("Stationary bike ride", "Exercise bike"),
        ("Step-up", "Bench, dumbbells"),
        ("Thoracic rotation", nil),
        ("Triceps extension", "Dumbbells"),
        ("Turkish get-up", "Kettlebell"),
        ("Waiter carry", "Dumbbells"),
        ("Walking lunge", "Dumbbells"),
        ("World\u{2019}s greatest stretch", nil),
    ]

    @Test("There are 69 built-in exercises with unique ids and names")
    func builtInCount() {
        let all = Exercise.builtIn
        #expect(all.count == 69)
        #expect(Set(all.map(\.id)).count == all.count)
        #expect(Set(all.map(\.name)).count == all.count)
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
        #expect(Exercise.builtIn.count { $0.tags.kind == .conditioning } == 9)
    }

    @Test("Built-ins are sorted A to Z")
    func builtInSorted() {
        let names = Exercise.builtIn.map(\.name)
        #expect(names == names.sorted { $0.localizedStandardCompare($1) == .orderedAscending })
        #expect(names.first == "Arm circles backward")
        #expect(names.last == "World\u{2019}s greatest stretch")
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
            "Arm circles forward", "Arm circles backward", "Running",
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
            level: nil,
            muscleGroups: [.chest],
            equipment: [.bench, .dumbbells],
            plan: plan,
            tags: tags,
        ).equipmentLine == "Bench, dumbbells")
        #expect(Exercise(
            id: "b",
            name: "B",
            level: nil,
            muscleGroups: [.chest],
            equipment: [.rings, .band, .kettlebell],
            plan: plan,
            tags: tags,
        ).equipmentLine == "Band, kettlebell, rings")
    }

    @Test("Every equipment has a display name")
    func equipmentNames() {
        #expect(EquipmentList.builtIn.names(of: Equipment.builtIn) == [
            "Balance board", "Band", "Barbell", "Bench", "Bicycle", "Dumbbells", "Exercise bike",
            "Jump rope", "Kettlebell", "Medicine ball", "Pull-up bar", "Rings", "Rowing machine",
        ])
    }

    @Test("Search is case-insensitive and matches anywhere in the name")
    func searchMatches() {
        #expect(Exercise.builtIn.matching("PRESS").map(\.name) == [
            "Barbell bench press", "Barbell overhead press", "Dumbbell bench press",
            "Incline dumbbell press", "Overhead press", "Pallof press",
        ])
        #expect(Exercise.builtIn.matching("curl").map(\.name) == [
            "Biceps curl", "Hammer curl",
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
            #expect(Exercise.builtIn.matching(query).map(\.name) == ["Pull-up"])
        }
        #expect(Exercise.builtIn.matching("push up").map(\.name) == [
            "Decline push-up", "Incline push-up", "Push-up", "Ring push-up",
        ])
        for query in ["farmer's", "farmer\u{2019}s", "farmers", "FARMERS CARRY"] {
            #expect(Exercise.builtIn.matching(query).map(\.name) == ["Farmer\u{2019}s carry"])
        }
    }

    @Test("Words in another order find a name only when no name holds them as typed")
    func wordsInAnyOrder() {
        for query in ["forward arm", "Forward arm circles", "forw arm"] {
            #expect(Exercise.builtIn.matching(query).map(\.name) == ["Arm circles forward"])
        }
        for query in ["pushup ring", "push-up ring", "up ring"] {
            #expect(Exercise.builtIn.matching(query).map(\.name) == ["Ring push-up"])
        }
        #expect(Exercise.builtIn.matching("carry farmers").map(\.name) == ["Farmer\u{2019}s carry"])
        // "Bench press" as typed, so not every name with a word for each.
        #expect(["Press, bench", "Bench press"].matching("bench press") { $0 } == ["Bench press"])
        // Each word starts one of the name's: "orward" starts none.
        #expect(Exercise.builtIn.matching("orward arm").isEmpty)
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
