import Testing
@testable import WorkoutRules

@Suite("Difficulty")
struct DifficultyTests {
    /// Someone's own: one whose name holds a built-in's, and one whose name holds none.
    private static let depth = CreatedExercise(name: "Depth pushup", muscleGroups: [])
    private static let sled = CreatedExercise(name: "Sled drag", muscleGroups: [.chest])
    private let list = ExerciseList(created: [Self.depth, Self.sled])

    private func exercise(_ name: String) throws -> Exercise {
        try #require(list.all.first { $0.name == name })
    }

    private func names(_ filter: ExerciseFilter, _ query: String = "") -> [String] {
        list.filtered(by: filter, matching: query).matches.map(\.name)
    }

    /// Swap exercise's list for `name` as it opened, then by the shortcut of that name.
    private func swapped(_ name: String, by shortcut: String) throws -> [Exercise] {
        let current = try exercise(name)
        var filter = list.swapFilter(for: current)
        filter.difficulty = try #require(
            Difficulty.shortcuts(around: list.difficulty(of: current))
                .first { $0.name == shortcut },
        ).range
        return list.filtered(by: filter, matching: "", openedFor: current.id).matches
    }

    @Test("Every built-in's difficulty is on the scale, one no longer offered's too")
    func builtIns() {
        for exercise in Exercise.builtIn + Exercise.retired {
            #expect(exercise.difficulty.map(Difficulty.scale.contains) == true, "\(exercise.name)")
        }
    }

    @Test("A created one has the difficulty of the built-in its name holds, else none")
    func created() throws {
        #expect(try list.difficulty(of: exercise("Depth pushup")) == 2)
        #expect(try list.difficulty(of: exercise("Sled drag")) == nil)
    }

    @Test("A customized built-in keeps its own, whatever it is renamed")
    func customized() throws {
        let shipped = try #require(Exercise.builtIn(id: "ring-dip"))
        var settings = shipped.settings
        settings.name = "Push-up on rings"
        let renamed = Customization(of: shipped, to: settings)
        let list = ExerciseList(created: [], customizations: [renamed])
        #expect(try list.difficulty(of: #require(list.exercise(id: "ring-dip"))) == 5)
    }

    @Test("Shortcuts go around the exercise swapped, none of them empty; else they are the scale's")
    func shortcuts() {
        func ranges(_ current: Int?) -> [String: ClosedRange<Int>] {
            Dictionary(
                uniqueKeysWithValues: Difficulty.shortcuts(around: current)
                    .map { ($0.name, $0.range) },
            )
        }
        #expect(ranges(2) == ["Easier": 1 ... 1, "Same": 2 ... 2, "Harder": 3 ... 5])
        #expect(ranges(1) == ["Same": 1 ... 1, "Harder": 2 ... 5])
        #expect(ranges(5) == ["Easier": 1 ... 4, "Same": 5 ... 5])
        #expect(ranges(nil) == ["Easy": 1 ... 2, "Medium": 3 ... 3, "Hard": 4 ... 5])
    }

    @Test("On, it shows a range, easiest first; off, everything in the order it was")
    func filters() {
        let hard = names(ExerciseFilter(difficulty: 4 ... 5))
        #expect(hard == [
            "Barbell back squat", "Barbell deadlift", "Burpee", "Chin-up", "Pull-up",
            "Ring push-up", "Ring dip", "Turkish get-up",
        ])
        #expect(names(ExerciseFilter()) == list.all.map(\.name))
    }

    @Test("One with no difficulty shows only while the filter is off")
    func unrated() {
        #expect(names(ExerciseFilter(muscleGroups: [.chest])).contains("Sled drag"))
        for level in Difficulty.scale {
            #expect(!names(ExerciseFilter(difficulty: level ... level)).contains("Sled drag"))
        }
    }

    @Test("It holds with the other filters and the search, and in the sections one piece short")
    func combines() {
        let filter = ExerciseFilter(
            muscleGroups: [.chest],
            difficulty: 2 ... 3,
            equipment: [.piece(.bench)],
        )
        let shown = list.filtered(by: filter, matching: "")
        #expect(shown.matches.map(\.name) == ["Decline push-up"])
        #expect(shown.alsoNeeds.flatMap(\.items).map(\.name)
            == ["Dumbbell bench press", "Incline dumbbell press", "Barbell bench press"])
        #expect(names(filter, "ring").isEmpty)
        #expect(names(ExerciseFilter(difficulty: 5 ... 5), "ring") == ["Ring dip"])
    }

    @Test("Swapping Push-up, Harder and Easier show the chest exercises either side of it")
    func swaps() throws {
        #expect(try swapped("Push-up", by: "Harder").map(\.name)
            == ["Barbell bench press", "Decline push-up", "Ring push-up", "Ring dip"])
        // Then those that work the chest only along the way, as in the list without it.
        let easier = try swapped("Push-up", by: "Easier")
        #expect(easier.prefix { $0.mainGroups.contains(.chest) }.map(\.name) == ["Incline push-up"])
        #expect(try swapped("Depth pushup", by: "Same").map(\.name).contains("Depth pushup"))
    }

    @Test("A swap's search looks past the filters it opened with, but not past Difficulty")
    func swapSearch() throws {
        let pushUp = try exercise("Push-up")
        var filter = list.swapFilter(for: pushUp)
        filter.difficulty = 4 ... 5
        let found = list.filtered(by: filter, matching: "up", openedFor: pushUp.id).matches
        #expect(found.map(\.name) == ["Chin-up", "Pull-up", "Ring push-up", "Turkish get-up"])
    }

    /// What is typed goes from `old` to `new`, with `picked` the view picked.
    private func typed(
        _ filter: ExerciseFilter,
        from old: String,
        to new: String,
        in picked: SwapView,
    ) -> ExerciseFilter {
        filter.moved(from: picked.shown(matching: old), to: picked.shown(matching: new))
    }

    @Test("A search from a progression turns Difficulty off, and so does going back to it")
    func searchFromProgression() throws {
        let pushUp = try exercise("Push-up")
        let opened = list.swapFilter(for: pushUp)
        var filter = opened
        filter.difficulty = 2 ... 2
        filter = typed(filter, from: "", to: "r", in: .progression)
        #expect(filter == opened)
        #expect(list.filtered(by: filter, matching: "ring dip", openedFor: pushUp.id)
            .matches.map(\.name) == ["Ring dip"])
        // Chosen while searching, it holds as more is typed, until the progression is back.
        filter.difficulty = 5 ... 5
        #expect(typed(filter, from: "r", to: "ring", in: .progression).difficulty == 5 ... 5)
        #expect(typed(filter, from: "ring", to: "", in: .progression) == opened)
    }

    @Test("Chosen in All exercises, Difficulty stays on as a search starts and ends")
    func searchFromAll() {
        let filter = ExerciseFilter(muscleGroups: [.chest], difficulty: 2 ... 2)
        #expect(typed(filter, from: "", to: "ring", in: .all) == filter)
        #expect(typed(filter, from: "ring", to: "", in: .all) == filter)
    }

    @Test("A progression keeps its own order, narrowed by nothing but Difficulty")
    func progression() throws {
        let filter = ExerciseFilter(
            muscleGroups: [.legs],
            difficulty: 2 ... 3,
            equipment: [.piece(.rings)],
        )
        #expect(try list.progression(with: exercise("Depth pushup"), by: filter).map(\.name)
            == ["Push-up", "Depth pushup", "Decline push-up"])
    }

    @Test("Its button reads the range, one number alone, and nothing at the whole scale")
    func words() {
        let range = ExerciseFilter(difficulty: 3 ... 5)
        #expect(range.difficultyLabel == "Difficulty 3\u{2013}5")
        #expect(range.difficultySpoken == "3 to 5")
        #expect(ExerciseFilter(difficulty: 3 ... 3).difficultyLabel == "Difficulty 3")
        #expect(ExerciseFilter(difficulty: 1 ... 5).difficultyLabel == nil)
        #expect(!ExerciseFilter(difficulty: 1 ... 5).isOn)
        #expect(range.isOn)
    }
}
