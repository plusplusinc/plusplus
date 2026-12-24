import Foundation
import Testing
@testable import WorkoutStore

/// Which rows are done once, and what VoiceOver says of a superset by it.
@Suite("Supersets of one round")
struct SupersetDoneOnceTests {
    private let superset = UUID()

    /// A superset of two rows, then a plain one, with these sets.
    private func workout(_ sets: [Int]) throws -> Workout {
        var rows = try zip(["Push-up", "Plank", "Pull-up"], sets).map { name, count in
            try WorkoutExercise.builtIn(name) { $0.sets = count }
        }
        rows[0].supersetID = superset
        rows[1].supersetID = superset
        return Workout(exercises: rows)
    }

    @Test(
        "Raising a superset's rounds from one to two makes it repeat, and lowering them undoes it",
    )
    func roundsChange() throws {
        var workout = try workout([1, 1, 1])
        let ids = workout.exercises.map(\.id)
        #expect(workout.doneOnce == Set(ids))
        #expect(workout.supersetText(of: ids[0]) == "Back to back with Plank")
        #expect(workout.supersetText(of: ids[1]) == "Back to back with Push-up")
        #expect(workout.supersetText(of: ids[2]) == nil)

        var row = workout.exercises[0]
        row.plan.sets = 2
        workout.update(row)
        #expect(workout.doneOnce == [ids[2]])
        #expect(workout.supersetText(of: ids[1]) == "In a superset with Push-up")

        row.plan.sets = 1
        workout.update(row)
        #expect(workout.doneOnce == Set(ids))
    }

    @Test("A superset stored with unequal counts repeats while any member does")
    func unequalCounts() throws {
        let workout = try workout([1, 2, 1])
        #expect(workout.doneOnce == [workout.exercises[2].id])
        #expect(workout.supersetText(of: workout.exercises[0].id) == "In a superset with Plank")
    }

    @Test(
        "A place in a superset reads as a set with one round, as a round with more",
        arguments: [(1, "Set 1 of 1"), (2, "Round 1 of 2")],
    )
    func place(sets: Int, reads: String) throws {
        let workout = try workout([sets, sets, 1])
        #expect(workout.goesInRounds(workout.exercises[0].id) == (sets > 1))
        #expect(!workout.goesInRounds(workout.exercises[2].id))
        let locale = Locale(identifier: "en_US")
        let (live, now) = WatchFixture.run(workout, sets: 0, then: 10)
        let face = try #require(live.watchFace(at: now, locale: locale))
        #expect(face.spokenCaption.replacingOccurrences(of: "\u{00A0}", with: " ") == reads)
        #expect(live.watchList(locale: locale).first?.spokenDetail == reads)
    }
}
