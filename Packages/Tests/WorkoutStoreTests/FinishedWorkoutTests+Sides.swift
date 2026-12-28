import Foundation
import Testing
@testable import WorkoutStore

/// A side of a set put right on its own: the other side, the count of sets, and the plan stay,
/// and what reads the pair follows its lesser side.
extension FinishedWorkoutTests {
    /// Three sets of 10 a side at 20 lb, as planned.
    private func splitSquat() throws -> WorkoutExercise {
        try .builtIn("Bulgarian split squat") {
            $0.sets = 3
            $0.target = .reps(10)
            $0.weight = Weight(20, .pounds)
        }
    }

    private func side(_ side: Side, round: Int = 1, of finished: FinishedWorkout) -> PlannedSet {
        PlannedSet(row: finished.workout.exercises[0].id, round: round, side: side)
    }

    private func numbers(_ reps: Int, _ pounds: Double = 20) -> SetNumbers {
        SetNumbers(target: .reps(reps), weight: Weight(pounds, .pounds))
    }

    @Test("One side put right changes that side alone, and the pair stays one set")
    func oneSide() throws {
        let before = try finished(Workout(name: "", exercises: [splitSquat()]))
        let left = side(.left, of: before)
        let after = before.workoutSession.correcting(left, to: numbers(8))
        #expect(after.sets.map(\.numbers) == [numbers(8)] + Array(repeating: numbers(10), count: 5))
        #expect(after.sets.map(\.plannedNumbers) == before.workoutSession.sets
            .map(\.plannedNumbers))
        #expect(after.setsDone == 3)
        // The pair's own key is neither side.
        #expect(before.workoutSession.correcting(left.wholeSet, to: numbers(8))
            == before.workoutSession)
    }

    @Test("The page gives a pair's sides left then right, each at its own numbers")
    func reviewedSides() throws {
        let before = try finished(Workout(name: "", exercises: [splitSquat()]))
        let right = side(.right, of: before)
        var after = before.workoutSession.correcting(right, to: numbers(8, 25))
        // As a merge with the Watch's could leave them.
        after.sets.swapAt(0, 1)
        let sets = try #require(after.loggedExercises(in: .builtIn).first).sets(locale: locale)
        #expect(sets.count == 3)
        #expect(sets[0].title == "Set 1")
        #expect(sets[0].editable.map(\.id) == [side(.left, of: before), right])
        #expect(sets[0].editable.map { $0.row.plannedNumbers(round: 1) } == [
            numbers(10), numbers(8, 25),
        ])
        #expect(sets[0].label.full == "10/8×20/25")
        #expect(sets[0].spoken.contains("left 10 reps at 20 pounds"))
        #expect(sets[0].spoken.contains("right 8 reps at 25 pounds"))
    }

    @Test(
        "A set with one side done gives that side and names it; one done with no side gives itself",
    )
    func reviewedHalves() throws {
        let row = UUID()
        func reviewed(_ sides: [Side?]) throws -> ReviewedSet {
            let sets = sides.map {
                LogFixture.set("side-plank", .time(seconds: 45), side: $0, row: row)
            }
            let exercise = try #require(LogFixture.workoutSession(daysAgo: 0, sets)
                .loggedExercises(in: .builtIn).first)
            return try #require(exercise.sets(locale: locale).first)
        }
        let left = try reviewed([.left])
        #expect(left.editable.map(\.id.side) == [.left])
        #expect(left.title == "Set 1 · Left")
        #expect(left.isOneSide)
        #expect(try !reviewed([.left, .right]).isOneSide)
        #expect(try reviewed([nil]).editable.map(\.id.side) == [nil])
        // The left done, then Per side turned off and the set done whole.
        let whole = try reviewed([.left, nil])
        #expect(whole.editable.map(\.id.side) == [nil])
        #expect(whole.title == "Set 1")
        #expect(!whole.isOneSide)
    }

    @Test("What was done, its plan, and its top set follow the lesser side")
    func figuresFollow() throws {
        let before = try finished(Workout(name: "", exercises: [splitSquat()]))
        var after = before.workoutSession
        for round in 1 ... 3 {
            after = after.correcting(side(.left, round: round, of: before), to: numbers(8))
        }
        let exercise = try #require(after.loggedExercises(in: .builtIn).first)
        let first = try #require(exercise.sets(locale: locale).first)
        #expect(first.label.full == "8/10×20")
        #expect(first.isLess && !first.isMore)
        #expect(exercise.topSet == TopSet(numbers(8)))
        #expect(exercise.planNote(locale: locale)?.against == .less)
    }

    @Test("Sides at two weights count as the lighter, whatever its reps")
    func lighterCounts() throws {
        let before = try finished(Workout(name: "", exercises: [splitSquat()]))
        let after = before.workoutSession
            .correcting(side(.left, of: before), to: numbers(6, 25))
        let round = try #require(after.loggedExercises(in: .builtIn).first?.rounds.first)
        #expect(round.counted.numbers == numbers(10, 20))
    }

    @Test("Log's change since last time follows the lesser side, and not the other")
    func logFollows() {
        let earlier = LogFixture.workoutSession(daysAgo: 1, [Side.left, .right].map {
            LogFixture.set("bulgarian-split-squat", .reps(10), LogFixture.pounds(20), side: $0)
        })
        let later = LogFixture.workoutSession(daysAgo: 0, earlier.sets)
        func change(_ side: Side, to reps: Int) -> Change? {
            let set = PlannedSet(row: LogFixture.row, round: 1, side: side)
            let corrected = later.correcting(set, to: numbers(reps))
            return WorkoutLog(workoutSessions: [corrected, earlier])
                .exercises(of: corrected, in: .builtIn).first?.change
        }
        #expect(change(.left, to: 8) == .down(.reps(2)))
        #expect(change(.right, to: 12) == .same)
    }

    @Test("A plan that took what was done follows a side put right, as its lesser side")
    func planFollows() throws {
        var finished = try finished(Workout(name: "", exercises: [splitSquat()]))
        let row = finished.workout.exercises[0].id
        func next() -> [SetNumbers] {
            (1 ... 3).map { finished.next.exercises[0].plannedNumbers(round: $0) }
        }
        finished.adopt(row, true)
        finished.workoutSession = finished.workoutSession
            .correcting(side(.right, of: finished), to: numbers(8))
        #expect(next() == [numbers(8), numbers(10), numbers(10)])
        // More on one side is no more for the pair.
        finished.workoutSession = finished.workoutSession
            .correcting(side(.right, of: finished), to: numbers(12))
        #expect(next() == Array(repeating: numbers(10), count: 3))
    }
}
