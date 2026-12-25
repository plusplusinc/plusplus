import Testing
@testable import WorkoutStore

@Suite("Exercise search")
struct ExerciseSearchTests {
    private func found(_ query: String) -> [String] {
        Exercise.builtIn.matching(query).map(\.name)
    }

    @Test("A plural finds what the singular does", arguments: [
        ("push-ups", "push-up"), ("pullups", "pullup"), ("lunges", "lunge"), ("squats", "squat"),
        ("presses", "press"), ("goblet squats", "goblet squat"), ("stretches", "stretch"),
    ])
    func plurals(plural: String, singular: String) {
        #expect(!found(singular).isEmpty)
        #expect(found(plural) == found(singular))
    }

    @Test("A plural is of a whole word: rows are not Rowing")
    func pluralOfAWholeWord() {
        #expect(found("row").contains("Rowing"))
        #expect(found("rows").contains("Barbell row"))
        #expect(!found("rows").contains("Rowing"))
    }

    @Test("Words match in any order, and a last one still being typed by its start")
    func anyOrder() {
        #expect(found("press bench") == [
            "Barbell bench press",
            "Close-grip bench press",
            "Dumbbell bench press",
            "Incline barbell bench press",
            "Incline dumbbell press",
            "Smith machine bench press",
        ])
        #expect(found("press pal") == ["Pallof press"])
    }

    @Test("Every typed word has to match")
    func everyWord() {
        #expect(found("goblet curl").isEmpty)
    }

    @Test("Another name finds the exercise", arguments: [
        ("shoulder press", "Overhead press"),
        ("ohp", "Barbell overhead press"),
        ("RDL", "Romanian deadlift"),
        ("bicep curls", "Biceps curl"),
        ("farmers walk", "Farmer\u{2019}s carry"),
        ("one arm row", "Dumbbell row"),
        ("chest fly", "Dumbbell fly"),
        ("lying tricep extension", "Skull crusher"),
        ("rope pushdown", "Triceps pushdown"),
        ("pec deck", "Machine chest fly"),
        ("stairmaster", "Stair climber"),
    ])
    func otherNames(query: String, name: String) {
        #expect(found(query).contains(name))
    }

    @Test("Another name still finds a built-in someone renamed")
    func renamed() throws {
        let press = try Exercise.builtIn(named: "Overhead press")
        var settings = press.settings
        settings.name = "Seated press"
        let list = ExerciseList.builtIn.customizing(press.id, to: settings)
        #expect(list.matching("shoulder press").map(\.name).contains("Seated press"))
    }

    @Test("Another name is not taken, so an exercise can be created by it")
    func otherNameIsFree() {
        #expect(ExerciseList.builtIn.offersCreate(for: "Shoulder press"))
    }

    @Test("Other names belong to built-ins, and none is a built-in's own name")
    func otherNamesAreOthers() {
        for (id, names) in Exercise.otherNamesByID {
            #expect(Exercise.builtIn(id: id) != nil, "\(id)")
            for name in names {
                #expect(!Exercise.builtIn.hasExercise(named: name), "\(name)")
            }
        }
    }
}
