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
            by: filter ?? list.filter(openingFor: [current]),
            matching: query,
            opened: filter == nil ? [current.id] : nil,
        ).matches.map(\.name)
    }

    @Test("It opens on the exercise's groups and kind, the exercise itself in its place")
    func opens() throws {
        #expect(try list.filter(openingFor: [exercise("Push-up")])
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
            return try list.filter(openingFor: [#require(list.exercise(id: created.id))])
        }
        #expect(try filter("Depth pushup", [.shoulders, .arms])
            == ExerciseFilter(muscleGroups: [.shoulders, .arms], kind: .strength))
        #expect(try filter("Depth pushup", [])
            == ExerciseFilter(muscleGroups: [.chest], kind: .strength))
        #expect(try filter("Zq", [], .mobility) == ExerciseFilter(kind: .mobility))
    }

    @Test("For several, it opens on all their groups and most of their kinds, each of them listed")
    func opensForSeveral() throws {
        let members = try ["Depth pushup", "Goblet squat", "Calf stretch"].map(exercise)
        let filter = list.filter(openingFor: members)
        #expect(filter.muscleGroups.isSuperset(of: [.chest, .legs]))
        #expect(filter.kind == .strength)
        let shown = list.filtered(by: filter, matching: "", opened: Set(members.map(\.id)))
            .matches.map(\.id)
        #expect(members.filter { !shown.contains($0.id) } == [])
        // An emptied progression's shows everything.
        #expect(list.filter(openingFor: []) == ExerciseFilter())
    }

    @Test("One with no groups set is in its A to Z place until a filter is changed")
    func opensWithGrouplessOne() throws {
        let names = try shown(for: "Depth pushup", typing: "")
        #expect(names.filter { $0.hasPrefix("De") || $0.hasPrefix("Dumbbell bench") }
            == ["Decline push-up", "Depth pushup", "Dumbbell bench press"])
        // Chosen, the same filters leave it out, as any other's.
        let chosen = try list.filter(openingFor: [exercise("Depth pushup")])
        #expect(try !shown(for: "Depth pushup", typing: "", chosen).contains("Depth pushup"))
        #expect(try !shown(typing: "").contains("Depth pushup"))
    }

    @Test("Create carries nothing of the filters its search looks past, and all of chosen ones")
    func creates() throws {
        let pushUp = try exercise("Push-up")
        let filter = list.filter(openingFor: [pushUp])
        let looking = list.creation(from: "pull", by: filter, opened: [pushUp.id])
        #expect(looking.name == "Pull")
        #expect(looking.muscleGroups.isEmpty)
        #expect(list.creation(from: "", by: filter, opened: [pushUp.id]).muscleGroups == [.chest])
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
        let opened = try list.filter(openingFor: [exercise("Push-up")])
        #expect(try shown(typing: "Pull-up", opened).isEmpty)
    }

    @Test("The kind it opened with, picked in a search looking past it, is a filter chosen")
    func picksTheKindItOpenedWith() {
        let opened = ExerciseFilter(kind: .strength)
        let searched = opened.inForce(isAsOpened: true, matching: "stretch")
        var picked = searched
        picked.toggle(.strength)
        let change = opened.keeping(picked, from: searched)
        #expect(change.filter == opened)
        #expect(!change.isLevelAlone)
    }

    @Test("Level changed in a search leaves the filters it opened with on, and looked past")
    func changesLevelAlone() {
        let opened = ExerciseFilter(muscleGroups: [.chest], kind: .strength)
        let searched = opened.inForce(isAsOpened: true, matching: "ring")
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
        let opened = list.filter(openingFor: [pushUp])
        var changed = opened
        turn(&changed)
        return list.listed(
            after: opened.keeping(changed, from: opened),
            matching: "",
            swapping: pushUp,
            in: .progression,
            opened: [pushUp.id],
        ).map(\.name)
    }

    @Test("It opens on Progression for an exercise in one, a created one's namesake's among them")
    func opensOnView() throws {
        #expect(try list.swapView(openingFor: exercise("Depth pushup")) == .progression)
        #expect(try list.swapView(openingFor: exercise("Dumbbell bench press")) == .all)
    }

    @Test("A filter turned on from Progression leaves it for the matches; Level narrows it there")
    func listedOnceChanged() throws {
        #expect(try listed { $0.level = 3 ... 5 } == ["Decline push-up", "Ring push-up"])
        let rings = try listed { $0.equipment = [.piece(.rings)] }
        #expect(rings == ["Ring dip", "Ring push-up"])
    }
}
