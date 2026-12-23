import Testing
@testable import WorkoutStore

@Suite("Exercise filters")
struct ExerciseFilterTests {
    private let list = ExerciseList.builtIn

    private func names(_ filter: ExerciseFilter, _ query: String = "") -> [String] {
        list.filtered(by: filter, matching: query).matches.map(\.name)
    }

    @Test("An empty filter leaves the list as it is")
    func emptyFilter() {
        #expect(!ExerciseFilter().isOn)
        #expect(names(ExerciseFilter()) == list.all.map(\.name))
    }

    @Test("One muscle group shows what works it, mainly or along the way")
    func muscleOne() {
        let shown = Set(names(ExerciseFilter(muscleGroups: [.legs])))
        #expect(shown.isSuperset(of: ["Calf raise", "Goblet squat", "Romanian deadlift"]))
        #expect(!shown.contains("Plank"))
        #expect(!shown.contains("Biceps curl"))
    }

    @Test("Two muscle groups show only what works both, those that mainly work one first")
    func muscleAllOf() {
        let filter = ExerciseFilter(muscleGroups: [.legs, .core])
        let shown = list.filtered(by: filter, matching: "").matches
        let shownNames = Set(shown.map(\.name))
        // A goblet squat mainly works legs and abs along the way; a calf raise works legs alone.
        #expect(shownNames.contains("Goblet squat"))
        #expect(!shownNames.contains("Calf raise"))
        #expect(!shownNames.contains("Plank"), "Plank works core alone")
        let mainly = shown.map { !$0.mainGroups.isDisjoint(with: filter.muscleGroups) }
        #expect(mainly == mainly.sorted { $0 && !$1 }, "Main matches come first")
    }

    @Test("Farmer's carry is a main match under Back, and under Core only along the way")
    func farmersCarryUnderBack() {
        let carry = "Farmer\u{2019}s carry"
        let back = list.filtered(by: ExerciseFilter(muscleGroups: [.back]), matching: "").matches
        let mainlyBack = back.prefix { !$0.mainGroups.isDisjoint(with: [.back]) }
        #expect(mainlyBack.map(\.name).contains(carry))
        let core = list.filtered(by: ExerciseFilter(muscleGroups: [.core]), matching: "").matches
        let mainlyCore = core.prefix { !$0.mainGroups.isDisjoint(with: [.core]) }
        #expect(!mainlyCore.map(\.name).contains(carry))
    }

    @Test("Those that mainly work a chosen group come first, then those that work it along the way")
    func mainlyFirst() {
        let shown = list.filtered(by: ExerciseFilter(muscleGroups: [.back]), matching: "").matches
        let mainly = shown.prefix { !$0.mainGroups.isDisjoint(with: [.back]) }
        let along = shown.dropFirst(mainly.count)
        #expect(!mainly.isEmpty && !along.isEmpty)
        #expect(along.allSatisfy { $0.mainGroups.isDisjoint(with: [.back]) })
    }

    @Test("A created exercise matches by its checked groups, as a main match")
    func createdByGroups() {
        let created = CreatedExercise(name: "Zebra press", muscleGroups: [.arms])
        let list = ExerciseList(created: [created])
        let shown = list.filtered(by: ExerciseFilter(muscleGroups: [.arms]), matching: "")
            .matches.map(\.name)
        #expect(shown.contains("Zebra press"))
        let strength = list.filtered(by: ExerciseFilter(kind: .strength), matching: "")
        #expect(strength.matches.contains { $0.name == "Zebra press" })
    }

    @Test("Kind shows one kind; the balance exercise is Strength")
    func kind() {
        let stretches = list.filtered(by: ExerciseFilter(kind: .mobility), matching: "").matches
        #expect(!stretches.isEmpty)
        #expect(stretches.allSatisfy { $0.kind == .mobility })
        #expect(names(ExerciseFilter(kind: .strength)).contains("Balance board hold"))
    }

    @Test("Picking the chosen kind again clears it; picking another replaces it")
    func toggleKind() {
        var filter = ExerciseFilter()
        filter.toggle(.mobility)
        #expect(filter.kind == .mobility)
        filter.toggle(.strength)
        #expect(filter.kind == .strength)
        filter.toggle(.strength)
        #expect(filter.kind == nil)
    }

    @Test("Equipment shows what needs nothing beyond the chosen pieces, and no bodyweight one")
    func equipment() {
        let shown = Set(names(ExerciseFilter(equipment: [.piece(.dumbbells)])))
        #expect(shown.contains("Biceps curl"))
        #expect(!shown.contains("Dumbbell row"))
        #expect(!shown.contains("Push-up"))
    }

    @Test("Bodyweight exercises show only with No equipment chosen")
    func bodyweight() {
        let alone = list.filtered(by: ExerciseFilter(equipment: [.none]), matching: "").matches
        #expect(alone.contains { $0.name == "Push-up" })
        #expect(alone.allSatisfy { $0.equipment.isEmpty })
        let both = Set(names(ExerciseFilter(equipment: [.none, .piece(.dumbbells)])))
        #expect(both.isSuperset(of: ["Push-up", "Biceps curl"]))
    }

    @Test("Every filter and the search must hold together")
    func together() {
        let filter = ExerciseFilter(muscleGroups: [.back, .core], kind: .mobility)
        let shown = names(filter)
        #expect(shown.contains("Cat-cow"))
        #expect(!shown.contains("Pull-up"))
        let searched = names(filter, "cat")
        #expect(searched.contains("Cat-cow"))
        #expect(!searched.contains("Child\u{2019}s pose"))
    }

    @Test("A button reads its choices alphabetically, both for two, a count past two")
    func labels() {
        #expect(ExerciseFilter().muscleLabel == nil)
        #expect(ExerciseFilter(muscleGroups: [.chest, .back]).muscleLabel == "Back, Chest")
        #expect(ExerciseFilter(muscleGroups: [.back, .chest, .core]).muscleLabel == "3 muscles")
        #expect(ExerciseFilter(kind: .mobility).kindLabel == "Mobility")
        let two = ExerciseFilter(equipment: [.piece(.bench), .piece(.dumbbells)])
        #expect(two.equipmentLabel(.builtIn) == "Bench, Dumbbells")
        let three = ExerciseFilter(equipment: [.piece(.bench), .none, .piece(.dumbbells)])
        #expect(three.equipmentLabel(.builtIn) == "No equipment +2")
    }

    @Test("Every muscle belongs to the group it is worked under")
    func muscleGroups() {
        let groups: [ExerciseTags.Muscle: MuscleGroup] = [
            .chest: .chest, .lats: .back, .upperBack: .back, .lowerBack: .back,
            .frontDelts: .shoulders, .sideDelts: .shoulders, .rearDelts: .shoulders,
            .biceps: .arms, .triceps: .arms, .forearms: .arms, .hipFlexors: .legs, .glutes: .legs,
            .quads: .legs, .hamstrings: .legs, .calves: .legs, .abs: .core, .obliques: .core,
        ]
        for (muscle, group) in groups {
            #expect(muscle.group == group)
        }
    }

    @Test("Exercises one piece short go under that piece, never also in the matches")
    func alsoNeeds() throws {
        let chest = list.filtered(
            by: ExerciseFilter(muscleGroups: [.chest], equipment: [.piece(.dumbbells)]),
            matching: "",
        )
        #expect(chest.matches.isEmpty)
        let bench = try #require(chest.alsoNeeds.first)
        #expect(bench.piece == .bench)
        #expect(Set(bench.items.map(\.name))
            .isSuperset(of: ["Dumbbell bench press", "Incline dumbbell press"]))
        let back = list.filtered(
            by: ExerciseFilter(muscleGroups: [.back], equipment: [.piece(.dumbbells)]),
            matching: "",
        )
        let shown = Set(back.matches.map(\.id))
        #expect(back.alsoNeeds.allSatisfy { section in
            section.items.allSatisfy { !shown.contains($0.id) }
        })
    }

    @Test("Sections run by how many exercises each holds, most first, wherever their pieces list")
    func biggestSectionFirst() {
        let others = EquipmentList.builtIn.all.filter { $0 != .dumbbells }
        let (first, last) = (others[0], others[others.count - 1])
        let sections = NeedsSection<Int>.sections(
            of: Array(0 ..< 5),
            chosen: [.dumbbells],
            in: .builtIn,
            uses: { $0 == 0 ? [.dumbbells, first] : [.dumbbells, last] },
        )
        #expect(sections.map(\.piece) == [last, first])
        #expect(sections.map(\.items) == [[1, 2, 3, 4], [0]])
    }

    @Test("Only No equipment chosen has no Also needs")
    func noEquipmentHasNoSections() {
        let filtered = list.filtered(by: ExerciseFilter(equipment: [.none]), matching: "")
        #expect(filtered.alsoNeeds.isEmpty)
    }

    @Test("Create carries the chosen kind, Strength with none, which its line doesn't read")
    func carriedKind() {
        #expect(ExerciseFilter(kind: .mobility).carriedKind == .mobility)
        #expect(ExerciseFilter(muscleGroups: [.legs]).carriedKind == .strength)
    }

    @Test("Create's line reads the groups, then the equipment, bodyweight alone by name")
    func carriedLine() {
        #expect(ExerciseFilter(
            muscleGroups: [.back, .chest],
            kind: .strength,
            equipment: [.piece(.bench), .piece(.dumbbells)],
        ).carriedLine(.builtIn) == "Back, Chest, Bench, Dumbbells")
        #expect(ExerciseFilter(muscleGroups: [.chest], equipment: [.none])
            .carriedLine(.builtIn) == "Chest, Bodyweight")
        #expect(ExerciseFilter(kind: .mobility).carriedLine(.builtIn) == nil)
        // No equipment beside a piece carries only the piece, so the line names only the piece.
        let both = ExerciseFilter(equipment: [.none, .piece(.band)])
        #expect(both.carriedEquipment == [.band])
        #expect(both.carriedLine(.builtIn) == "Band")
    }

    @Test("An unnamed exercise takes the first name no exercise has")
    func unusedName() {
        let base = ExerciseList.unnamedExerciseName
        #expect(list.unusedName(base) == base)
        let taken = ExerciseList(created: [CreatedExercise(name: base, muscleGroups: [])])
        #expect(taken.unusedName(base) == "\(base) 2")
    }
}
