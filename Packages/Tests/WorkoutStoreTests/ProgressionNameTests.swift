import Foundation
import Testing
@testable import WorkoutRules

/// The name a progression someone made has: the one that appears by itself, and one they set.
@Suite("Progression names")
struct ProgressionNameTests {
    private static let depth = CreatedExercise(name: "Depth pushup", muscleGroups: [])
    private let list = ExerciseList(created: [Self.depth])

    /// The name for exercises called `names`, each created, easiest first.
    private func name(_ names: String..., working groups: Set<MuscleGroup> = []) -> String {
        let created = names.map { CreatedExercise(name: $0, muscleGroups: groups) }
        let list = ExerciseList(created: created)
        return list.name(for: created.compactMap { list.exercise(id: $0.id) })
    }

    private func own(in list: ExerciseList) -> [Progression] {
        list.progressions.filter { !$0.isBuiltIn }
    }

    @Test("The whole words they share, as the easiest's name has them")
    func sharedWords() {
        #expect(name("Dumbbell bench press", "Barbell bench press") == "Bench press")
        #expect(name("Push-up", "Depth pushup") == "Push-up")
        #expect(name("Weighted pull up", "Pull-up") == "Pull up")
        // Not part of a word, nor one of a letter or two, nor one that names nothing.
        #expect(name("Press", "Pressing") == "Progression")
        #expect(name("L sit", "L hang") == "Progression")
        #expect(name("Row with a band", "Squat with a band") == "Band")
        // Of two that read the same, the one without the mark.
        #expect(name("Bench press - wide", "Bench press - close") == "Bench press")
    }

    @Test("Sharing no words, the muscle most of them mainly work, else Progression")
    func sharedMuscle() throws {
        func name(_ names: String...) throws -> String {
            try list.name(for: names.map { name in
                try #require(list.all.first { $0.name == name })
            })
        }
        #expect(try name("Push-up", "Dumbbell bench press") == "Chest")
        #expect(try name("Depth pushup", "Dumbbell bench press") == "Chest")
        #expect(try name("Push-up", "Dumbbell bench press", "Goblet squat") == "Chest")
        #expect(try name("Push-up", "Goblet squat") == "Progression")
        // Two muscles as common, A to Z.
        #expect(self.name("Sled drag", "Rope climb", working: [.back, .arms]) == "Arms")
    }

    @Test("It follows the exercises until someone sets one, which then stays")
    func follows() throws {
        let made = list.making(.start("dumbbell-bench-press", with: "barbell-bench-press"))
        let progression = try #require(own(in: made).first)
        #expect(progression.name == "Bench press")
        let third = made.making(.add("push-up", to: progression.id))
        #expect(own(in: third).map(\.name) == ["Chest"])

        // Saved as it read, it is theirs too.
        let named = made.making(.rename(progression.id, to: " Bench press "))
            .making(.add("push-up", to: progression.id))
        #expect(own(in: named).map(\.name) == ["Bench press"])
    }

    @Test("A name taken gets a number, and one someone set never does for one that appeared")
    func taken() throws {
        let start = ProgressionEdit.start("push-up", with: "dumbbell-bench-press")
        let one = list.making(start, at: Date(timeIntervalSince1970: 1))
        let first = try #require(own(in: one).first)
        let two = one.making(start, at: Date(timeIntervalSince1970: 2))
        #expect(own(in: two).map(\.name) == ["Chest", "Chest 2"])
        #expect(two.progression(id: first.id)?.name == "Chest")

        // The later one, named, takes it from the one that only appeared.
        let later = try #require(own(in: two).first { $0.id != first.id })
        #expect(!two.canNameProgression("chest", besides: later.id))
        let named = two.making(.rename(first.id, to: "Presses"))
            .making(.rename(later.id, to: "Chest"))
            .making(start, at: Date(timeIntervalSince1970: 0))
        #expect(named.progression(id: later.id)?.name == "Chest")
        #expect(own(in: named).map(\.name) == ["Chest", "Chest 2", "Presses"])

        // And gives way to one of the app's, as a later version's would be.
        let shipped = Progression.Shipped(id: "chest", name: "Chest", order: ["push-up"])
        #expect(named.readProgressions(shipped: [shipped]).map(\.name)
            == ["Chest", "Chest 2", "Chest 3", "Presses"])
    }

    @Test("Rename takes neither a blank nor another's name, but takes its own")
    func renames() throws {
        let made = list.making(.start("push-up", with: "dumbbell-bench-press"))
        let id = try #require(own(in: made).first).id
        for refused in ["", "  ", "push ups"] {
            #expect(!made.canNameProgression(refused, besides: id))
            #expect(made.making(.rename(id, to: refused)) == made)
        }
        #expect(made.canNameProgression("Chest", besides: id))
    }
}
