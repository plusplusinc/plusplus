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

    /// The names shown for a search of `query` in place of the exercise named `current`, by the
    /// filters its list opened with, or by `filter` once chosen.
    private func shown(
        for current: String = "Push-up",
        typing query: String,
        _ filter: ExerciseFilter? = nil,
    ) throws -> [String] {
        let current = try exercise(current)
        return list.filtered(
            by: filter ?? list.swapFilter(for: current),
            matching: query,
            openedFor: filter == nil ? current.id : nil,
        ).matches.map(\.name)
    }

    @Test("It opens on the exercise's groups and kind, the exercise itself in its place")
    func opens() throws {
        #expect(try list.swapFilter(for: exercise("Push-up"))
            == ExerciseFilter(muscleGroups: [.chest], kind: .strength))
        let names = try shown(typing: "")
        #expect(names.contains("Decline push-up"))
        #expect(names.contains("Push-up"))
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

    @Test("One with no groups set is in its A to Z place until a filter is changed")
    func opensWithGrouplessOne() throws {
        let names = try shown(for: "Depth pushup", typing: "")
        #expect(names.filter { $0.hasPrefix("De") || $0.hasPrefix("Dumbbell bench") }
            == ["Decline push-up", "Depth pushup", "Dumbbell bench press"])
        // Chosen, the same filters leave it out, as any other's.
        let chosen = try list.swapFilter(for: exercise("Depth pushup"))
        #expect(try !shown(for: "Depth pushup", typing: "", chosen).contains("Depth pushup"))
        #expect(try !shown(typing: "").contains("Depth pushup"))
    }

    @Test("Create carries nothing of the filters its search looks past, and all of chosen ones")
    func creates() throws {
        let pushUp = try exercise("Push-up")
        let filter = list.swapFilter(for: pushUp)
        let looking = list.creation(from: "pull", by: filter, openedFor: pushUp.id)
        #expect(looking.name == "Pull")
        #expect(looking.muscleGroups.isEmpty)
        #expect(list.creation(from: "", by: filter, openedFor: pushUp.id).muscleGroups == [.chest])
        #expect(list.creation(from: "pull", by: filter).muscleGroups == [.chest])
    }

    @Test("A search looks past the filters it opened with")
    func searchesEveryExercise() throws {
        #expect(try shown(typing: "Pull-up") == list.matching("Pull-up").map(\.name))
        // A space is nothing typed.
        #expect(try shown(typing: " ") == shown(typing: ""))
    }

    @Test("A search stays within filters someone chose, the ones it opened with among them")
    func searchKeepsChosenFilters() throws {
        let chest = ExerciseFilter(muscleGroups: [.chest])
        #expect(try shown(typing: "Pull-up", chest).isEmpty)
        #expect(try shown(typing: "push", chest).contains("Decline push-up"))
        #expect(try shown(typing: "Pull-up", list.swapFilter(for: exercise("Push-up"))).isEmpty)
    }

    @Test("The kind it opened with, picked in a search looking past it, is a filter chosen")
    func picksTheKindItOpenedWith() {
        let opened = ExerciseFilter(kind: .strength)
        let searched = opened.inForce(openedFor: "zq", matching: "stretch")
        var picked = searched
        picked.toggle(.strength)
        let change = opened.keeping(picked, from: searched)
        #expect(change.filter == opened)
        #expect(!change.isLevelAlone)
    }

    @Test("Level changed in a search leaves the filters it opened with on, and looked past")
    func changesLevelAlone() {
        let opened = ExerciseFilter(muscleGroups: [.chest], kind: .strength)
        let searched = opened.inForce(openedFor: "push-up", matching: "ring")
        var changed = searched
        changed.level = 4 ... 5
        let change = opened.keeping(changed, from: searched)
        #expect(change.filter == ExerciseFilter(
            muscleGroups: [.chest],
            kind: .strength,
            level: 4 ... 5,
        ))
        #expect(change.isLevelAlone)
    }

    /// The names listed in place of Push-up, seen in Progression, once `turn` has changed the
    /// filters it opened with.
    private func listed(_ turn: (inout ExerciseFilter) -> Void) throws -> [String] {
        let pushUp = try exercise("Push-up")
        let opened = list.swapFilter(for: pushUp)
        var changed = opened
        turn(&changed)
        return list.listed(
            after: opened.keeping(changed, from: opened),
            matching: "",
            swapping: pushUp,
            in: .progression,
            openedFor: pushUp.id,
        ).map(\.name)
    }

    @Test("A filter turned on from Progression leaves it for the matches; Level narrows it there")
    func listedOnceChanged() throws {
        #expect(try listed { $0.level = 3 ... 5 } == ["Decline push-up", "Ring push-up"])
        let rings = try listed { $0.equipment = [.piece(.rings)] }
        #expect(rings == ["Ring dip", "Ring push-up"])
    }

    @Test("Each progression names built-ins offered, none of them in two")
    func progressionsNameBuiltIns() {
        let ids = ExerciseList.progressions.flatMap(\.self)
        let offered = Set(ExerciseList.builtIn.all.map(\.id))
        #expect(ids.filter { !offered.contains($0) } == [])
        #expect(Set(ids).count == ids.count)
    }

    @Test("An exercise's progression is easiest first, itself in it, a customized one too")
    func progression() throws {
        let pushUps = ["Incline push-up", "Push-up", "Decline push-up", "Ring push-up"]
        #expect(try list.progression(with: exercise("Push-up")).map(\.name) == pushUps)
        #expect(try list.progression(with: exercise("Dumbbell bench press")).isEmpty)

        let shipped = try #require(Exercise.builtIn(id: "push-up"))
        var settings = shipped.settings
        settings.name = "Dip"
        settings.muscleGroups = []
        let renamed = Exercise(
            builtIn: shipped,
            customized: Customization(of: shipped, to: settings),
            equipment: .builtIn,
        )
        #expect(list.progression(with: renamed).map(\.id)
            == ["incline-push-up", "push-up", "decline-push-up", "ring-push-up"])
    }

    @Test("A created one is listed right after the built-in its name holds, only for its own swap")
    func progressionWithCreated() throws {
        #expect(try list.progression(with: exercise("Depth pushup")).map(\.name) == [
            "Incline push-up", "Push-up", "Depth pushup", "Decline push-up", "Ring push-up",
        ])
        #expect(try !list.progression(with: exercise("Push-up")).map(\.name)
            .contains("Depth pushup"))
        // One whose built-in is in none has none.
        let bench = CreatedExercise(name: "Slow dumbbell bench press", muscleGroups: [])
        let other = ExerciseList(created: [bench])
        #expect(try other.progression(with: #require(other.exercise(id: bench.id))).isEmpty)
    }
}
