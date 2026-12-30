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

    private func items(_ finished: FinishedWorkout) -> [FinishedItem] {
        finished.workoutSession.items(in: .builtIn, of: finished.workout)
    }

    @Test("An exercise in two rows is one, with the sets of both, where it was first done")
    func twice() throws {
        let items = try items(done(workout("Pull-up", "Plank", "Pull-up")))
        #expect(items.map(\.name) == ["Pull-up", "Plank"])
        #expect(items.map(\.logged.rounds.count) == [4, 2])
    }

    @Test("One with no set done isn't there")
    func undone() throws {
        let workout = try workout("Pull-up", "Plank")
        let first = workout.setOrder.filter { $0.row == workout.exercises[0].id }
        #expect(try items(done(workout, first)).map(\.name) == ["Pull-up"])
    }

    @Test("The workout's rows are the ones done, by row, then by exercise, else their own")
    func keysOfWorkout() throws {
        let finished = try done(workout("Pull-up", "Plank", "Push-up"))
        let done = items(finished)
        var changed = finished.workout
        #expect(done.keys(of: changed).count == 3)
        #expect(changed.exercises.map { done.keys(of: changed)[$0.id] } == done.map(\.id))

        // Plank taken out and added again at the top, Push-up taken out, a second Pull-up added.
        let readded = try WorkoutExercise.builtIn("Plank") { _ in }
        let second = try WorkoutExercise.builtIn("Pull-up") { _ in }
        changed.exercises = [readded, changed.exercises[0], second]
        let keys = done.keys(of: changed)
        #expect(keys[readded.id] == done[1].id)
        #expect(keys[changed.exercises[1].id] == done[0].id)
        #expect(keys[second.id] == .init(row: second.id, exercise: second.exercise.id))
        #expect(Set(keys.values).count == 3)
    }

    @Test("Two logs of a workout share its rows, one done in a row since taken out too")
    func sharedRows() throws {
        let old = try done(workout("Pull-up", "Plank"))
        let now = try done(workout("Plank", "Pull-up"))
        let earlier = old.workoutSession.items(in: .builtIn, of: now.workout)
        #expect(Set(earlier.map(\.id)) == Set(items(now).map(\.id)))
        #expect(Set(earlier.map(\.id.row)) == Set(now.workout.exercises.map(\.id)))
    }

    @Test("A superset is joined, and not once its workout is deleted")
    func superset() throws {
        let finished = try done(workout("Pull-up", "Push-up", "Plank", joins: true))
        #expect(items(finished).map(\.joinsNext) == [true, false, false])
        #expect(finished.workoutSession.items(in: .builtIn, of: nil)
            .map(\.joinsNext) == [false, false, false])
    }
}
