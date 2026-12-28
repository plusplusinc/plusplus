import Foundation
import Testing
@testable import WorkoutStore

@Suite("A finished workout's list, and where its rows are on the heart rate line")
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

    private func spans(_ finished: FinishedWorkout) -> [HeartRateSpan] {
        HeartRateReadings([], of: finished.workoutSession).spans(
            of: finished.workoutSession.loggedExercises(in: .builtIn),
            in: finished.workout,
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

    @Test("A superset is joined in both, and its rounds are one stretch for each of its rows")
    func superset() throws {
        let finished = try done(workout("Pull-up", "Push-up", "Plank", joins: true))
        let items = finished.items(in: .builtIn)
        #expect(items.map(\.joinsNext) == [true, false, false])
        #expect(finished.workoutSession.items(in: .builtIn, of: finished.workout)
            .map(\.joinsNext) == [true, false, false])
        let spans = spans(finished)
        #expect(items.stretches(of: items[0].id, on: spans) == [0 ... 0.3])
        #expect(items.stretches(of: items[1].id, on: spans) == [0.1 ... 0.4])
        #expect(items.stretches(of: items[2].id, on: spans).count == 1)
    }

    @Test("One gone back to has a stretch each time")
    func wentBack() throws {
        let workout = try workout("Pull-up", "Push-up")
        let order = workout.setOrder
        let finished = try done(workout, [order[0], order[2], order[1], order[3]])
        let items = finished.items(in: .builtIn)
        #expect(items.stretches(of: items[0].id, on: spans(finished)) == [0 ... 0.1, 0.2 ... 0.3])
    }

    @Test("A place in a rest is the row's whose set was just done, and before any, the first's")
    func places() throws {
        var workout = try workout("Pull-up", "Push-up")
        for index in workout.exercises.indices {
            workout.exercises[index].plan.rest = .byHand(seconds: 50)
        }
        let finished = try done(workout)
        let items = finished.items(in: .builtIn)
        let spans = spans(finished)
        #expect([0, 0.22, 0.26, 1].map { items.item(at: $0, on: spans) }
            == [items[0].id, items[0].id, items[1].id, items[1].id])
    }

    @Test("Its highest is the line's in its own time, a rest in it too, not another's sets between")
    func highest() throws {
        let finished = try done(workout("Pull-up", "Push-up", joins: true))
        // 100 but for a peak in the second row's first set, and a lower one in the first's second.
        let readings = (0 ... 100).map { index in
            HeartRate(
                beatsPerMinute: index == 15 ? 180 : index == 25 ? 150 : 100,
                at: start.addingTimeInterval(Double(index) * 10),
            )
        }
        let line = try #require(HeartRateReadings(readings, of: finished.workoutSession).line)
        let items = finished.items(in: .builtIn)
        #expect(items.highest(of: items[0].id, on: line, in: spans(finished))?.beats == 150)
        #expect(items.highest(of: items[1].id, on: line, in: spans(finished))?.beats == 180)
    }

    @Test("Its highest counts one reached in a rest between its sets")
    func highestInARest() throws {
        let finished = try done(workout("Pull-up", rest: 60))
        let readings = (0 ... 100).map { index in
            HeartRate(
                beatsPerMinute: index == 12 ? 170 : 100,
                at: start.addingTimeInterval(Double(index) * 10),
            )
        }
        let line = try #require(HeartRateReadings(readings, of: finished.workoutSession).line)
        let items = finished.items(in: .builtIn)
        let peak = try #require(items.highest(of: items[0].id, on: line, in: spans(finished)))
        #expect(peak.beats == 170)
        #expect(!spans(finished).contains { $0.start <= peak.at && peak.at <= $0.end })
    }
}
