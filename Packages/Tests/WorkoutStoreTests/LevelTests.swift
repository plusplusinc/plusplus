import Testing
@testable import WorkoutRules

@Suite("Level")
struct LevelTests {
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
        var filter = list.filter(openingFor: [current])
        filter.level = try #require(
            Level.shortcuts(around: list.level(of: current))
                .first { $0.name == shortcut },
        ).range
        return list.filtered(by: filter, matching: "", opened: [current.id]).matches
    }

    @Test("Every built-in's level is on the scale, one no longer offered's too")
    func builtIns() {
        for exercise in Exercise.builtIn + Exercise.retired {
            #expect(exercise.level.map(Level.scale.contains) == true, "\(exercise.name)")
        }
    }

    @Test("A created one has the level of its place, else the built-in's its name holds, else none")
    func created() throws {
        let depth = Self.depth.id
        let sled = Self.sled.id
        func level(_ id: Exercise.ID, in list: ExerciseList) throws -> Int? {
            try list.level(of: #require(list.exercise(id: id)))
        }
        // In none, by its name alone.
        let out = list.making(.remove(depth, from: "push-ups"))
        #expect(try level(depth, in: out) == 2)
        #expect(try level(sled, in: list) == nil)
        // The nearest built-in's before it, past one that is created itself.
        let ring = ["incline-push-up", "push-up", "decline-push-up", "ring-push-up", depth]
        let hard = list.making(.reorder("push-ups", to: ring))
        #expect(try level(depth, in: hard) == 4)
        let both = hard.making(.add(sled, to: "push-ups"))
        #expect(try level(sled, in: both) == 4)
        // The highest across its progressions: after Inverted row in one, Ring push-up in the
        // other.
        let rows = ["inverted-row", sled, "chin-up", "pull-up"]
        let pulls = list.making(.add(sled, to: "pull-ups")).making(.reorder("pull-ups", to: rows))
        #expect(try level(sled, in: pulls) == level("inverted-row", in: list))
        let two = both.making(.add(sled, to: "pull-ups")).making(.reorder("pull-ups", to: rows))
        #expect(try level(sled, in: two) == 4)
        // With none before it, the lowest after.
        let first = list.making(.start(sled, with: "ring-dip"))
        #expect(try level(sled, in: first) == 5)
        let starts = first.making(.start(sled, with: "push-up"))
        #expect(try level(sled, in: starts) == 2)
    }

    @Test("A customized built-in keeps its own, whatever it is renamed")
    func customized() throws {
        let shipped = try #require(Exercise.builtIn(id: "ring-dip"))
        var settings = shipped.settings
        settings.name = "Push-up on rings"
        let renamed = Customization(of: shipped, to: settings)
        let list = ExerciseList(created: [], customizations: [renamed])
        #expect(try list.level(of: #require(list.exercise(id: "ring-dip"))) == 5)
    }

    @Test("Shortcuts go around the exercise swapped, none of them empty; else they are the scale's")
    func shortcuts() {
        func ranges(_ current: Int?) -> [String: ClosedRange<Int>] {
            Dictionary(
                uniqueKeysWithValues: Level.shortcuts(around: current)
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
        let hard = names(ExerciseFilter(level: 4 ... 5))
        #expect(hard == [
            "Barbell back squat", "Barbell deadlift", "Burpee", "Chin-up", "Pull-up",
            "Ring push-up", "Ring dip", "Turkish get-up",
        ])
        #expect(names(ExerciseFilter()) == list.all.map(\.name))
    }

    @Test("One with no level shows only while the filter is off")
    func unrated() {
        #expect(names(ExerciseFilter(muscleGroups: [.chest])).contains("Sled drag"))
        for level in Level.scale {
            #expect(!names(ExerciseFilter(level: level ... level)).contains("Sled drag"))
        }
    }

    @Test("It holds with the other filters and the search, and in the sections one piece short")
    func combines() {
        let filter = ExerciseFilter(
            muscleGroups: [.chest],
            level: 2 ... 3,
            equipment: [.piece(.bench)],
        )
        let shown = list.filtered(by: filter, matching: "")
        #expect(shown.matches.map(\.name) == ["Decline push-up"])
        #expect(shown.alsoNeeds.flatMap(\.items).map(\.name)
            == ["Dumbbell bench press", "Incline dumbbell press", "Barbell bench press"])
        #expect(names(filter, "ring").isEmpty)
        #expect(names(ExerciseFilter(level: 5 ... 5), "ring") == ["Ring dip"])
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

    @Test("A swap's search looks past the filters it opened with, but not past Level")
    func swapSearch() throws {
        let pushUp = try exercise("Push-up")
        var filter = list.filter(openingFor: [pushUp])
        filter.level = 4 ... 5
        let found = list.filtered(by: filter, matching: "up", opened: [pushUp.id]).matches
        #expect(found.map(\.name) == ["Chin-up", "Pull-up", "Ring push-up", "Turkish get-up"])
    }

    /// What is typed goes from `old` to `new`, with Progression the view picked.
    private func typed(
        _ filter: ExerciseFilter,
        from old: String,
        to new: String,
    ) -> ExerciseFilter {
        let picked = SwapView.progression
        return filter.moved(from: picked.shown(matching: old), to: picked.shown(matching: new))
    }

    @Test("A search from a progression turns Level off, and so does going back to it")
    func searchFromProgression() throws {
        let pushUp = try exercise("Push-up")
        let opened = list.filter(openingFor: [pushUp])
        var filter = opened
        filter.level = 2 ... 2
        filter = typed(filter, from: "", to: "r")
        #expect(filter == opened)
        #expect(list.filtered(by: filter, matching: "ring dip", opened: [pushUp.id])
            .matches.map(\.name) == ["Ring dip"])
        // Chosen while searching, it holds as more is typed, until the progression is back.
        filter.level = 5 ... 5
        #expect(typed(filter, from: "r", to: "ring") == filter)
        #expect(typed(filter, from: "ring", to: "") == opened)
    }

    @Test("A progression keeps its own order, narrowed by nothing but Level")
    func progression() throws {
        let filter = ExerciseFilter(
            muscleGroups: [.legs],
            level: 2 ... 3,
            equipment: [.piece(.rings)],
        )
        // In two, VoiceOver's count is of every row in both.
        let pushUp = try exercise("Push-up")
        let two = list.making(.add(pushUp.id, to: "squats"))
        #expect(two.listed(
            after: (filter: filter, isLevelAlone: true),
            matching: "",
            swapping: pushUp,
            in: .progression,
            opened: [pushUp.id],
        ).map(\.name) == [
            "Push-up", "Depth pushup", "Decline push-up", "Goblet squat", "Push-up",
        ])
    }

    @Test("Its button reads the range, one number alone, and nothing at the whole scale")
    func words() {
        let range = ExerciseFilter(level: 3 ... 5)
        #expect(range.levelLabel == "Level 3\u{2013}5")
        #expect(range.levelSpoken == "3 to 5")
        #expect(ExerciseFilter(level: 3 ... 3).levelLabel == "Level 3")
        #expect(ExerciseFilter(level: 1 ... 5).levelLabel == nil)
        #expect(!ExerciseFilter(level: 1 ... 5).isOn)
        #expect(range.isOn)
    }
}
