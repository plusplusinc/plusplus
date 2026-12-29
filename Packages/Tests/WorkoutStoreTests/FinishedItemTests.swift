import Foundation
import Testing
@testable import WorkoutStore

@Suite("A finished workout's list")
struct FinishedItemTests {
    private let start = Date(timeIntervalSinceReferenceDate: 800_000_000)

    /// A workout of `names`, two sets each, `rest` seconds after each, the first two joined with
    /// `joins`.
    private func workout(_ names: String..., joins: Bool = false, rest: Int = 0) throws -> Workout {
        var workout = try Workout(name: "", exercises: names.map { name in
            try .builtIn(name) {
                $0.sets = 2
                $0.rest = .byHand(seconds: rest)
            }
        })
        if joins {
            workout.join(workout.exercises[0].id, .below)
        }
        return workout
    }

    /// `workout` with the sets of `order` logged 100 s apart, over 1000 s.
    private func done(_ workout: Workout, _ order: [PlannedSet]? = nil) throws -> FinishedWorkout {
        var session = WorkoutSession(workoutID: workout.id, workoutName: "", startedAt: start)
        for (index, set) in (order ?? workout.setOrder).enumerated() {
            let row = try #require(workout.exercises.first { $0.id == set.row })
            session = session.logging(
                set, of: row, at: start.addingTimeInterval(Double(index + 1) * 100),
            )
        }
        return FinishedWorkout(
            workoutSession: session.finishing(at: start.addingTimeInterval(1000)),
            workout: workout,
        )
    }

    @Test("An exercise in two rows is two after Finish, each its own sets, and one in Log")
    func twice() throws {
        let finished = try done(workout("Pull-up", "Plank", "Pull-up"))
        let items = finished.items(in: .builtIn)
        #expect(items.map(\.name) == ["Pull-up", "Plank", "Pull-up"])
        #expect(items.map { $0.logged?.rounds.count } == [2, 2, 2])
        let inLog = finished.workoutSession.items(in: .builtIn, of: finished.workout)
        #expect(inLog.map(\.name) == ["Pull-up", "Plank"])
        #expect(inLog.map { $0.logged?.rounds.count } == [4, 2])
    }

    @Test("One done in a row since taken out comes last")
    func takenOut() throws {
        let finished = try done(workout("Pull-up", "Plank"))
        var after = finished.workout
        after.exercises.removeFirst()
        let items = FinishedWorkout(workoutSession: finished.workoutSession, workout: after)
            .items(in: .builtIn)
        #expect(items.map(\.name) == ["Plank", "Pull-up"])
        #expect(items.allSatisfy { $0.logged != nil })
    }

    @Test("A superset is joined in both")
    func superset() throws {
        let finished = try done(workout("Pull-up", "Push-up", "Plank", joins: true))
        let items = finished.items(in: .builtIn)
        #expect(items.map(\.joinsNext) == [true, false, false])
        #expect(finished.workoutSession.items(in: .builtIn, of: finished.workout)
            .map(\.joinsNext) == [true, false, false])
    }
}
