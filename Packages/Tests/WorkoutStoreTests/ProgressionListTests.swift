import Testing
@testable import WorkoutRules

/// What Add to progression lists.
@Suite("Add to progression's list")
struct ProgressionListTests {
    private static let depth = CreatedExercise(name: "Depth pushup", muscleGroups: [])
    private static let sled = CreatedExercise(name: "Sled drag", muscleGroups: [])
    private let list = ExerciseList(created: [Self.depth, Self.sled])

    private func shown(
        _ groups: Set<MuscleGroup>,
        _ query: String = "",
        isAsOpened: Bool = false,
    ) -> [String] {
        list.progressions(
            by: ExerciseFilter(muscleGroups: groups),
            matching: query,
            isAsOpened: isAsOpened,
        ).map(\.name)
    }

    @Test("Each says where it starts and ends")
    func spans() {
        #expect(list.progression(id: "pull-ups")?.span == "Inverted row to Pull-up")
        let one = list.making(.remove("inverted-row", from: "pull-ups"))
            .making(.remove("chin-up", from: "pull-ups"))
        #expect(one.progression(id: "pull-ups")?.span == "Pull-up")
    }

    @Test("Muscle goes by what its exercises mainly work, a name by the search's folding")
    func filters() {
        #expect(shown([]) == ["Lunges", "Pull-ups", "Push-ups", "Squats"])
        #expect(shown([.chest]) == ["Push-ups"])
        #expect(shown([.legs, .chest]) == ["Lunges", "Push-ups", "Squats"])
        #expect(shown([], "pullup") == ["Pull-ups"])
        #expect(shown([], "bench").isEmpty)
    }

    @Test("It opens on the exercise's groups, its namesake's, or none where nothing would show")
    func opens() throws {
        func opening(_ name: String) throws -> Set<MuscleGroup> {
            try list.progressionFilter(
                openingFor: #require(list.all.first { $0.name == name }),
            ).muscleGroups
        }
        #expect(try opening("Dumbbell bench press") == [.chest])
        #expect(try opening("Depth pushup") == [.chest])
        #expect(try opening("Sled drag") == [])
        #expect(try opening("Plank") == [])
    }

    @Test("A search looks past the filter it opened with, and stays within one chosen")
    func searches() {
        #expect(shown([.chest], "squat", isAsOpened: true) == ["Squats"])
        #expect(shown([.chest], " ", isAsOpened: true) == ["Push-ups"])
        #expect(shown([.chest], "squat").isEmpty)
    }

    /// Whether Level, on at 1 to 2, still is once `edit` is made to `list` in a swap of `current`.
    private func keepsLevel(
        after edit: ProgressionEdit,
        to list: ExerciseList,
        swapping current: Exercise.ID,
    ) -> Bool {
        var easier = ExerciseFilter()
        easier.level = 1 ... 2
        let filter = list.making(edit).filter(easier, after: edit, swapping: current)
        #expect(filter == easier || !filter.isLevelOn)
        return filter.isLevelOn
    }

    @Test("Level turns off where it would hide an exercise just added, and stays where it shows")
    func showsAdded() {
        func keepsLevel(after edit: ProgressionEdit) -> Bool {
            self.keepsLevel(after: edit, to: list, swapping: "push-up")
        }
        #expect(keepsLevel(after: .add("push-up", to: "squats")))
        // A ring dip is 5, and a sled drag has no Level.
        #expect(!keepsLevel(after: .start("push-up", with: "ring-dip")))
        #expect(!keepsLevel(after: .add(Self.sled.id, to: "push-ups")))
    }

    @Test("Level turns off once the exercise swapped is in no progression, and not before")
    func levelInNone() throws {
        let list = list.making(.start("push-up", with: "ring-dip"))
        let own = try #require(list.progressions.first { !$0.isBuiltIn })
        #expect(keepsLevel(after: .delete(own.id), to: list, swapping: "push-up"))
        #expect(!keepsLevel(after: .delete(own.id), to: list, swapping: "ring-dip"))
    }
}
