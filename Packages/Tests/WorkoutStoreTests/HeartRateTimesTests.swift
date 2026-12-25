import Foundation
import Testing
@testable import WorkoutStore

@Suite("Whose a finished workout's time is, and which of its exercises were a superset")
struct HeartRateTimesTests {
    private let start = Date(timeIntervalSinceReferenceDate: 800_000_000)

    private func row(_ name: String, sets: Int, rest: Int) throws -> WorkoutExercise {
        try .builtIn(name) {
            $0.sets = sets
            $0.rest = .byHand(seconds: rest)
        }
    }

    /// `workout` with the sets of `order` logged at `seconds`, over 1000 s.
    private func done(
        _ workout: Workout,
        _ order: [PlannedSet]? = nil,
        at seconds: [Double],
        change: (inout WorkoutSession) -> Void = { _ in },
    ) throws -> (heartRate: HeartRateReadings, exercises: [LoggedExercise]) {
        var session = WorkoutSession(workoutID: workout.id, workoutName: "", startedAt: start)
        for (set, at) in zip(order ?? workout.setOrder, seconds) {
            let row = try #require(workout.exercises.first { $0.id == set.row })
            session = session.logging(set, of: row, at: start.addingTimeInterval(at))
        }
        change(&session)
        let finished = session.finishing(at: start.addingTimeInterval(1000))
        return (
            HeartRateReadings([], of: finished),
            finished.loggedExercises(in: .builtIn),
        )
    }

    private func starts(_ times: [HeartRateTime]) -> [Int] {
        times.map { Int(($0.start * 1000).rounded()) }
    }

    @Test("A rest is the set's just done, +15 s and a skip counted, and a timed set its own time")
    func rests() throws {
        let plank = try WorkoutExercise.builtIn("Plank") {
            $0.sets = 1
            $0.target = .time(seconds: 60)
        }
        let workout = try Workout(
            name: "",
            exercises: [row("Barbell bench press", sets: 4, rest: 90), plank],
        )
        let (heartRate, exercises) = try done(workout, at: [100, 300, 500, 700, 900]) {
            $0.sets[1].restAdjustment = 30
            $0.sets[2].restSkippedAt = 520
        }
        let times = heartRate.times(of: exercises, in: workout)
        #expect(starts(times) == [0, 190, 420, 520, 840])
        #expect(times.map(\.set) == [1, 2, 3, 4, 1])
        #expect(times.last?.name == "Plank")
    }

    @Test("A set logged before its rest was over begins no later than its log")
    func early() throws {
        let workout = try Workout(
            name: "",
            exercises: [row("Barbell bench press", sets: 2, rest: 300)],
        )
        let (heartRate, exercises) = try done(workout, at: [100, 200])
        #expect(starts(heartRate.times(of: exercises, in: workout)) == [0, 200])
    }

    @Test("With its workout gone, a rest is the exercise's own")
    func deletedWorkout() throws {
        let bench = try row("Barbell bench press", sets: 2, rest: 10)
        let workout = Workout(name: "", exercises: [bench])
        let (heartRate, exercises) = try done(workout, at: [100, 900])
        let own = bench.exercise.defaultRest(for: bench.plan.target)
        #expect(starts(heartRate.times(of: exercises, in: nil)) == [0, 100 + own])
    }

    @Test("A superset done in turns is one, and one its workout only became since isn't")
    func supersets() throws {
        var workout = try Workout(name: "", exercises: [
            row("Barbell bench press", sets: 2, rest: 60),
            row("Pull-up", sets: 2, rest: 60),
            row("Plank", sets: 2, rest: 60),
        ])
        let oneByOne = try done(workout, at: [100, 200, 300, 400, 500, 600]).exercises
        workout.join(workout.exercises[0].id, .below)
        #expect(workout.supersets(in: oneByOne).map(\.count) == [1, 1, 1])
        let inTurns = try done(workout, at: [100, 200, 300, 400, 500, 600]).exercises
        #expect(workout.supersets(in: inTurns).map(\.count) == [2, 1])
    }
}
