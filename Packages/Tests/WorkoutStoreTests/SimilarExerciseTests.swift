import Testing
@testable import WorkoutRules

/// Which exercises a swap offers first.
@Suite("Similar exercises")
struct SimilarExerciseTests {
    /// Someone's own, with nothing said of it but its name.
    private static let depth = CreatedExercise(name: "Depth pushup", muscleGroups: [])
    private let list = ExerciseList(created: [Self.depth])

    private func similar(to name: String, in list: ExerciseList? = nil) throws -> [String] {
        let list = list ?? self.list
        let exercise = try #require(list.all.first { $0.name == name })
        return list.similar(to: exercise).map(\.name)
    }

    @Test("A created exercise with no muscles finds the one its name holds, and is found by it")
    func byName() throws {
        let depth = try similar(to: "Depth pushup")
        #expect(depth.first == "Push-up")
        for name in ["Incline push-up", "Decline push-up", "Ring push-up"] {
            #expect(depth.contains(name), "\(name)")
        }
        let found = try similar(to: "Push-up")
        for name in ["Incline push-up", "Decline push-up", "Ring push-up", "Depth pushup"] {
            #expect(found.contains(name), "\(name)")
        }
    }

    @Test("One with a muscle group finds others of the group after its name's")
    func byGroup() throws {
        let chest = CreatedExercise(name: "Depth pushup", muscleGroups: [.chest])
        let found = try similar(to: "Depth pushup", in: ExerciseList(created: [chest]))
        #expect(found.first == "Push-up")
        #expect(found.count == 6)
        let groups = try found.map { try Exercise.builtIn(named: $0).muscleGroups }
        #expect(groups.allSatisfy { $0.contains(.chest) })
    }

    @Test("Every built-in finds at most six, never itself")
    func everyBuiltIn() {
        for exercise in list.all {
            let found = list.similar(to: exercise)
            #expect(found.count <= 6)
            #expect(!found.contains { $0.id == exercise.id }, "\(exercise.name)")
        }
    }

    @Test("A stretch isn't offered for strength work, on its muscle or its group")
    func stretches() {
        let legs = CreatedExercise(name: "Zq", muscleGroups: [.legs])
        let list = ExerciseList(created: [legs])
        for exercise in list.all where !exercise.isStretch {
            let stretches = list.similar(to: exercise).filter(\.isStretch).map(\.name)
            #expect(stretches.isEmpty, "\(exercise.name)")
        }
    }

    @Test("The list to pick from leaves out the exercise swapped, built in or created")
    func leavesOutItself() throws {
        for name in ["Push-up", "Depth pushup"] {
            let id = try #require(list.all.first { $0.name == name }).id
            let shown = list.filtered(by: ExerciseFilter(), matching: "", besides: id).matches
            #expect(shown.map(\.id) == list.all.map(\.id).filter { $0 != id }, "\(name)")
        }
    }

    @Test("A name of a letter or two is alike to none by its name")
    func shortName() throws {
        let short = CreatedExercise(name: "Up", muscleGroups: [])
        #expect(try similar(to: "Up", in: ExerciseList(created: [short])).isEmpty)
    }
}
