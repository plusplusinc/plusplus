import Foundation
import Testing
@testable import WorkoutRules

/// Splitting a workout into sections, and what every change of its rows keeps true of them.
@Suite("Workout sections")
struct WorkoutSectionTests {
    private let plain: Workout
    private let ids: [WorkoutExercise.ID]

    init() throws {
        plain = try Workout(
            exercises: ["Push-up", "Plank", "Pull-up", "Goblet squat", "Dumbbell row", "Burpee"]
                .map { try .builtIn($0) },
        )
        ids = plain.exercises.map(\.id)
    }

    /// The workout split after each run of `counts` rows, a run of none an empty section, named
    /// "A", "B", and on.
    private func split(_ counts: Int...) -> Workout {
        var workout = plain
        var rows = workout.exercises.indices.makeIterator()
        for (index, count) in counts.enumerated() {
            let section = WorkoutSection(name: String("ABCDEF".dropFirst(index).prefix(1)))
            workout.sections.append(section)
            for _ in 0 ..< count {
                if let row = rows.next() {
                    workout.exercises[row].sectionID = section.id
                }
            }
        }
        workout.normalizeSections()
        return workout
    }

    /// Each section's rows, as their places in the workout before.
    private func runs(_ workout: Workout) -> [[Int]] {
        workout.sections.map { section in
            workout.rows(in: section.id).compactMap { row in ids.firstIndex(of: row.id) }
        }
    }

    // MARK: - Making and removing

    @Test("A first section takes the row and all below it, the rows above in one of their own")
    func firstSection() {
        var workout = plain
        let made = workout.startSection(at: ids[2])
        #expect(runs(workout) == [[0, 1], [2, 3, 4, 5]])
        #expect(workout.sections.last?.id == made)
        #expect(workout.sections.map(\.name) == ["", ""])
        #expect(workout.exercises.map(\.id) == ids)
    }

    @Test("Started at the first row, it holds the whole workout")
    func firstRow() {
        var workout = plain
        #expect(workout.canStartSection(at: ids[0]))
        workout.startSection(at: ids[0])
        #expect(runs(workout) == [[0, 1, 2, 3, 4, 5]])
    }

    @Test("Started inside a section it splits that one alone; at a section's first row, nothing")
    func splits() {
        var workout = split(4, 2)
        #expect(!workout.canStartSection(at: ids[4]))
        workout.startSection(at: ids[4])
        #expect(runs(workout) == [[0, 1, 2, 3], [4, 5]])
        workout.startSection(at: ids[1])
        #expect(runs(workout) == [[0], [1, 2, 3], [4, 5]])
        #expect(workout.sections.map(\.name) == ["A", "", "B"])
    }

    @Test("Started at a superset's later row, it takes the superset from its first")
    func supersetStartsWhole() {
        var workout = plain
        workout.join(ids[1], .below)
        workout.startSection(at: ids[2])
        #expect(runs(workout) == [[0], [1, 2, 3, 4, 5]])
        #expect(!workout.canStartSection(at: ids[2]))
        #expect(workout.isInSuperset(ids[2]))
    }

    @Test("Removed, a section's rows join the one above, or below from the top, in order")
    func removes() {
        var workout = split(2, 2, 2)
        workout.removeSection(workout.sections[1].id)
        #expect(runs(workout) == [[0, 1, 2, 3], [4, 5]])
        #expect(workout.sections.map(\.name) == ["A", "C"])
        workout.removeSection(workout.sections[0].id)
        #expect(runs(workout) == [[0, 1, 2, 3, 4, 5]])
        #expect(workout.sections.map(\.name) == ["C"])
    }

    @Test("A workout whose last section was removed equals one that never had any")
    func removesTheOnlyOne() {
        var workout = plain
        workout.startSection(at: ids[2])
        for section in workout.sections {
            workout.removeSection(section.id)
        }
        #expect(workout == plain)
    }

    @Test("Added, a section is empty at the bottom; a row goes in the one named, or the last")
    func adds() throws {
        var workout = split(3, 3)
        let added = workout.addSection()
        #expect(runs(workout) == [[0, 1, 2], [3, 4, 5], []])
        let (last, first) = try (WorkoutExercise.builtIn("Plank"), WorkoutExercise.builtIn("Plank"))
        workout.add(last)
        workout.add(first, to: workout.sections[0].id)
        #expect(workout.section(of: last.id)?.id == added)
        #expect(workout.exercises.map(\.id) == ids.prefix(3) + [first.id] + ids.suffix(3) + [
            last.id,
        ])
    }

    @Test("A name is kept without the spaces around it")
    func renames() {
        var workout = split(6)
        workout.renameSection(workout.sections[0].id, to: "  Before anyone else is up \n")
        #expect(workout.sections.map(\.name) == ["Before anyone else is up"])
    }

    @Test("A section whose last row is removed stays, empty")
    func emptied() {
        var workout = split(1, 5)
        workout.remove(ids[0])
        #expect(runs(workout) == [[], [1, 2, 3, 4, 5]])
    }

    // MARK: - What normalizing restores

    @Test("A section listed twice is kept once, at its first place, with every row")
    func duplicateSections() {
        var workout = split(2, 2, 2)
        workout.sections.append(WorkoutSection(id: workout.sections[0].id, name: "Again"))
        workout.normalizeSections()
        #expect(workout.sections.map(\.name) == ["A", "B", "C"])
        #expect(runs(workout) == [[0, 1], [2, 3], [4, 5]])
    }

    @Test("A row in no section, or one the workout lacks, goes in the row above's, or the first")
    func strayRows() {
        var workout = split(2, 2, 2)
        workout.exercises[0].sectionID = nil
        workout.exercises[3].sectionID = UUID()
        workout.exercises[5].sectionID = nil
        workout.normalizeSections()
        #expect(runs(workout) == [[0, 1], [2, 3], [4, 5]])
    }

    @Test("A superset across two sections goes wholly in its first row's")
    func supersetAcrossSections() {
        var workout = split(3, 3)
        let superset = UUID()
        workout.exercises[2].supersetID = superset
        workout.exercises[3].supersetID = superset
        workout.normalizeSections()
        #expect(runs(workout) == [[0, 1, 2, 3], [4, 5]])
        #expect(workout.joinedToNext == [ids[2]])
    }

    @Test("Rows interleaved between sections go in the sections' order, each in the order it had")
    func interleaved() {
        var workout = split(3, 3)
        let (first, second) = (workout.sections[0].id, workout.sections[1].id)
        for index in workout.exercises.indices {
            workout.exercises[index].sectionID = index.isMultiple(of: 2) ? second : first
        }
        workout.normalizeSections()
        #expect(runs(workout) == [[1, 3, 5], [0, 2, 4]])
    }

    @Test("Without sections, no row is in one, and none is dropped")
    func withoutSections() {
        var workout = split(3, 3)
        workout.sections = []
        workout.normalizeSections()
        #expect(workout == plain)
    }

    // MARK: - Moving

    @Test("The end of a section and the start of the next are two places above one row")
    func movesAcross() {
        var workout = split(2, 2, 0, 2)
        let sections = workout.sections.map(\.id)
        workout.move(ids[0], to: WorkoutSlot(.before(ids[4]), section: sections[1]))
        #expect(runs(workout) == [[1], [2, 3, 0], [], [4, 5]])
        workout.move(ids[0], to: WorkoutSlot(.before(ids[4]), section: sections[2]))
        #expect(runs(workout) == [[1], [2, 3], [0], [4, 5]])
        workout.move(ids[0], to: WorkoutSlot(.before(ids[4]), section: sections[3]))
        #expect(runs(workout) == [[1], [2, 3], [], [0, 4, 5]])
        let movedAgain = workout.move(
            ids[0],
            to: WorkoutSlot(.before(ids[4]), section: sections[3]),
        )
        #expect(!movedAgain)
    }

    @Test("A superset's row moved to another section leaves it, and joins no row across an edge")
    func movesOutOfSuperset() {
        var workout = split(3, 3)
        workout.join(ids[1], .below)
        let second = workout.sections[1].id
        workout.move(
            ids[2],
            to: WorkoutSlot(.before(ids[3]), joining: .above, section: second),
        )
        #expect(runs(workout) == [[0, 1], [2, 3, 4, 5]])
        #expect(workout.joinedToNext.isEmpty)
    }

    @Test("A row leaving the middle of a superset at a section's end stays in the section")
    func leavesInPlace() {
        var workout = split(3, 3)
        workout.join(ids[0], .below)
        workout.join(ids[1], .below)
        workout.leaveSuperset(ids[1])
        #expect(runs(workout) == [[0, 2, 1], [3, 4, 5]])
        #expect(workout.joinedToNext == [ids[0]])
    }

    @Test("No superset spans a section's edge, by a join or by a node's drag")
    func noSupersetAcross() {
        let workout = split(3, 3)
        #expect(!workout.canJoin(ids[2], .below))
        #expect(!workout.canJoin(ids[3], .above))
        #expect(workout.canJoin(ids[2], .above))
        #expect(workout.regrouped(holding: ids[2], reaching: ids[3]) == nil)
        #expect(workout.regrouped(holding: ids[0], reaching: ids[2])?.superset.count == 3)
    }

    @Test("Move up and down cross a section's edge in one step, into an empty one too")
    func stepsAcross() throws {
        var workout = split(2, 0, 4)
        func step(_ row: Int, up: Bool) throws {
            let slot = up ? workout.slotMovingUp(ids[row]) : workout.slotMovingDown(ids[row])
            try workout.move(ids[row], to: #require(slot))
        }
        try step(1, up: false)
        #expect(runs(workout) == [[0], [1], [2, 3, 4, 5]])
        #expect(workout.moveAnnouncement(for: ids[1], wentUp: false) == "Moved to B, 1 of 1")
        try step(1, up: false)
        #expect(runs(workout) == [[0], [], [1, 2, 3, 4, 5]])
        #expect(workout.moveAnnouncement(for: ids[1], wentUp: false) == "Moved to C, 1 of 5")
        try step(1, up: false)
        #expect(runs(workout) == [[0], [], [2, 1, 3, 4, 5]])
        #expect(workout.moveAnnouncement(for: ids[1], wentUp: false) == "Moved below Pull-up")
        for _ in 0 ..< 3 {
            try step(1, up: true)
        }
        #expect(runs(workout) == [[0, 1], [], [2, 3, 4, 5]])
        #expect(workout.moveAnnouncement(for: ids[1], wentUp: true) == "Moved to A, 2 of 2")
        workout.renameSection(workout.sections[0].id, to: "")
        #expect(workout.moveAnnouncement(for: ids[1], wentUp: true) == "Moved to the section above")
        #expect(workout.slotMovingUp(ids[0]) == nil)
        #expect(workout.slotMovingDown(ids[5]) == nil)
    }

    @Test("Where empty sections aren't shown, Move up and down pass them")
    func stepsPastEmpty() throws {
        var workout = split(2, 0, 4)
        try workout.move(
            ids[1],
            to: #require(workout.slotMovingDown(ids[1], skippingEmpty: true)),
        )
        #expect(runs(workout) == [[0], [], [1, 2, 3, 4, 5]])
        try workout.move(ids[1], to: #require(workout.slotMovingUp(ids[1], skippingEmpty: true)))
        #expect(runs(workout) == [[0, 1], [], [2, 3, 4, 5]])
        let ended = split(6, 0)
        #expect(ended.slotMovingDown(ids[5], skippingEmpty: true) == nil)
    }

    // MARK: - Rebuilt

    @Test("Read through changed exercises, or in another unit, the sections stay as they were")
    func rebuilt() {
        let workout = split(2, 0, 4)
        #expect(runs(workout.read(as: .builtIn)) == runs(workout))
        #expect(runs(workout.weighed(as: .builtIn)) == runs(workout))
    }
}
