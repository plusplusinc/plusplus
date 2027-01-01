import Testing
@testable import WorkoutRules

@Suite("Progressions")
struct ProgressionTests {
    @Test("Each one the app comes with names built-ins offered, none of them in two")
    func shipped() {
        let ids = Progression.shipped.flatMap(\.order)
        let offered = Set(ExerciseList.builtIn.all.map(\.id))
        #expect(ids.filter { !offered.contains($0) } == [])
        #expect(Set(ids).count == ids.count)
        #expect(ExerciseList.builtIn.progressions.map(\.name)
            == ["Lunges", "Pull-ups", "Push-ups", "Squats"])
    }

    @Test("An exercise's is easiest first, itself in it, a customized one too")
    func order() throws {
        let pushUps = ["Incline push-up", "Push-up", "Decline push-up", "Ring push-up"]
        #expect(ExerciseList.builtIn.progressions(with: "push-up")
            .map { $0.exercises.map(\.name) } == [pushUps])
        #expect(ExerciseList.builtIn.progressions(with: "dumbbell-bench-press").isEmpty)

        let shipped = try #require(Exercise.builtIn(id: "push-up"))
        var settings = shipped.settings
        settings.name = "Dip"
        settings.muscleGroups = []
        let list = ExerciseList.builtIn.customizing("push-up", to: settings)
        #expect(list.progressions(with: "push-up").map { $0.exercises.map(\.name) }
            == [["Incline push-up", "Dip", "Decline push-up", "Ring push-up"]])
    }

    @Test("A created one is right after the built-in its name holds, for every exercise's")
    func created() {
        let depth = CreatedExercise(name: "Depth pushup", muscleGroups: [])
        let clap = CreatedExercise(name: "Clap push-up", muscleGroups: [])
        // One whose built-in is in none is in none.
        let bench = CreatedExercise(name: "Slow dumbbell bench press", muscleGroups: [])
        let list = ExerciseList(created: [depth, clap, bench])
        for id in [depth.id, "push-up"] {
            #expect(list.progressions(with: id).map { $0.exercises.map(\.name) } == [[
                "Incline push-up", "Push-up", "Clap push-up", "Depth pushup", "Decline push-up",
                "Ring push-up",
            ]])
        }
        #expect(list.progressions(with: bench.id).isEmpty)
    }
}
