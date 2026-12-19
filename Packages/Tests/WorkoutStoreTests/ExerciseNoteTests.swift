import Testing
@testable import WorkoutStore

/// An exercise's note as a value: whose it is, what it leaves alone, and that it is never a
/// customization.
@Suite("Exercise notes")
struct ExerciseNoteTests {
    private static let long =
        "Seat on 4, elbows tucked, pause two seconds at the bottom; left knee goes lighter"
    private static let benchID = "dumbbell-bench-press"

    @Test("A created exercise's note reaches its exercise, and every setting stays")
    func createdNote() {
        var created = CreatedExercise(name: "Cable fly", muscleGroups: [.chest], equipment: [])
        let plain = Exercise(created: created)
        created.note = "  \(Self.long)\n"
        let noted = Exercise(created: created)
        #expect(noted.note == Self.long)
        #expect(noted.settings == plain.settings)
        #expect(plain.note.isEmpty)

        let list = ExerciseList(created: [created]).noting(created.id, "Seat on 4")
        #expect(list.exercise(id: created.id)?.note == "Seat on 4")
        #expect(list.created(id: created.id)?.settings == created.settings)
    }

    @Test("A built-in with only a note is not customized")
    func noteIsNoCustomization() throws {
        let shipped = try #require(Exercise.builtIn(id: Self.benchID))
        let list = ExerciseList.builtIn.noting(Self.benchID, Self.long)
        let noted = try #require(list.exercise(id: Self.benchID))
        #expect(noted.note == Self.long)
        #expect(noted.settings == shipped.settings)
        #expect(list.customization(id: Self.benchID) == nil)
        // Its shipped name is its own, not held as a renamed one's: no other exercise has it.
        #expect(!list.hasExercise(named: shipped.name, besides: Self.benchID))
    }

    @Test("Customizing and clearing leave a built-in's note; a whitespace note is none")
    func noteOutlivesCustomizations() throws {
        let shipped = try #require(Exercise.builtIn(id: Self.benchID))
        var settings = shipped.settings
        settings.name = "Flat dumbbell press"
        settings.isPerSide = true

        let noted = ExerciseList.builtIn.noting(Self.benchID, "Seat on 4")
        let customized = noted.customizing(Self.benchID, to: settings)
        #expect(customized.exercise(id: Self.benchID)?.note == "Seat on 4")
        #expect(customized.exercise(id: Self.benchID)?.settings == settings)

        let cleared = customized.clearingCustomizations(Self.benchID)
        #expect(cleared.exercise(id: Self.benchID)?.note == "Seat on 4")
        #expect(cleared.exercise(id: Self.benchID)?.settings == shipped.settings)

        let removed = cleared.noting(Self.benchID, "  \n")
        #expect(removed.exercise(id: Self.benchID)?.note.isEmpty == true)
        #expect(removed == .builtIn)
    }

    @Test("A note keeps its line breaks and empty lines, trimmed only at its ends")
    func noteLines() {
        let lines = "Seat on 4\nPause at the bottom\n\nLeft knee goes lighter"
        #expect("\n \(lines) \n\n  \n".trimmedNote == lines)
        #expect(" \n\n \t\n".trimmedNote.isEmpty)
        let list = ExerciseList.builtIn.noting(Self.benchID, "\(lines)\n\n")
        #expect(list.exercise(id: Self.benchID)?.note == lines)
    }

    @Test("A note for an id no exercise has changes nothing")
    func unknownID() {
        #expect(ExerciseList.builtIn.noting("no-such-exercise", "Seat on 4") == .builtIn)
        #expect(ExerciseList(created: [], notes: ["no-such-exercise": "Seat on 4"]) == .builtIn)
    }
}
