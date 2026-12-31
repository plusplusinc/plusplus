import Testing
@testable import WorkoutRules

/// What Swap exercise's list opens with, and what a search in it finds.
@Suite("Swap exercise's list")
struct SwapListTests {
    /// Someone's own, with nothing said of it but its name.
    private static let depth = CreatedExercise(name: "Depth pushup", muscleGroups: [])
    private let list = ExerciseList(created: [Self.depth])

    private func exercise(_ name: String) throws -> Exercise {
        try #require(list.all.first { $0.name == name })
    }

    /// The names shown in place of the exercise named `current`, by the filters its list opened
    /// with, or by `filter`.
    private func shown(
        for current: String, typing query: String = "", _ filter: ExerciseFilter? = nil,
    ) throws -> [String] {
        let current = try exercise(current)
        let filter = filter ?? list.swapFilter(for: current)
        return list.filtered(by: filter, matching: query, swapping: current).matches.map(\.name)
    }

    @Test("It opens on the exercise's groups and kind, without the exercise")
    func opens() throws {
        #expect(try list.swapFilter(for: exercise("Push-up"))
            == ExerciseFilter(muscleGroups: [.chest], kind: .strength))
        let names = try shown(for: "Push-up")
        #expect(names.contains("Decline push-up"))
        #expect(!names.contains("Push-up"))
        #expect(!names.contains("Pull-up"))
    }

    @Test("It opens on a created one's groups, else its namesake's, else its kind alone")
    func opensOnCreated() throws {
        func filter(
            _ name: String, _ groups: Set<MuscleGroup>, _ kind: ExerciseKind = .strength,
        ) throws -> ExerciseFilter {
            let created = CreatedExercise(name: name, muscleGroups: groups, kind: kind)
            let list = ExerciseList(created: [created])
            return try list.swapFilter(for: #require(list.exercise(id: created.id)))
        }
        #expect(try filter("Depth pushup", [.shoulders, .arms])
            == ExerciseFilter(muscleGroups: [.shoulders, .arms], kind: .strength))
        #expect(try filter("Depth pushup", [])
            == ExerciseFilter(muscleGroups: [.chest], kind: .strength))
        #expect(try filter("Zq", [], .mobility) == ExerciseFilter(kind: .mobility))
    }

    @Test("Cleared, it shows every exercise but the one swapped, built in or created")
    func cleared() throws {
        for name in ["Push-up", "Depth pushup"] {
            #expect(try shown(for: name, ExerciseFilter())
                == list.all.map(\.name).filter { $0 != name })
        }
    }

    @Test("A search looks past the filters it opened with, the exercise swapped found too")
    func searchesEveryExercise() throws {
        #expect(try shown(for: "Push-up", typing: "Pull-up") == list.matching("Pull-up")
            .map(\.name))
        // Create makes none of its name, so left out it would leave the list empty.
        #expect(!list.offersCreate(for: "Depth pushup"))
        #expect(try shown(for: "Depth pushup", typing: "Depth pushup") == ["Depth pushup"])
        // A space is nothing typed.
        #expect(try shown(for: "Push-up", typing: " ") == shown(for: "Push-up"))
    }

    @Test("A search stays within filters someone chose")
    func searchKeepsChosenFilters() throws {
        let chest = ExerciseFilter(muscleGroups: [.chest])
        #expect(try shown(for: "Push-up", typing: "Pull-up", chest).isEmpty)
        #expect(try shown(for: "Push-up", typing: "push", chest).contains("Decline push-up"))
    }
}
