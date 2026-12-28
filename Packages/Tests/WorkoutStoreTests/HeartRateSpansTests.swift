import Foundation
import Testing
@testable import WorkoutStore

@Suite("When each set of a finished workout was done, and which exercises were a superset")
struct HeartRateSpansTests {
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

    /// Each span's start and end in seconds of the workout, `length` long.
    private func seconds(_ spans: [HeartRateSpan], of length: Double = 1000) -> [[Int]] {
        spans.map { [$0.start, $0.end].map { Int(($0 * length).rounded()) } }
    }

    @Test("A set runs from its rest's end, +15 s and a skip counted, and a timed set its own time")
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
        let spans = heartRate.spans(of: exercises, in: workout)
        #expect(seconds(spans) == [[0, 100], [190, 300], [420, 500], [520, 700], [840, 900]])
        #expect(spans.map(\.set.round) == [1, 2, 3, 4, 1])
        #expect(spans.last?.exercise == plank.exercise.id)
    }

    @Test("A timed set that opens the workout takes its own time, and no more than there was")
    func timedFirst() throws {
        let plank = try WorkoutExercise.builtIn("Plank") {
            $0.sets = 2
            $0.target = .time(seconds: 60)
        }
        let workout = Workout(name: "", exercises: [plank])
        let (heartRate, exercises) = try done(workout, at: [100, 130])
        #expect(seconds(heartRate.spans(of: exercises, in: workout)) == [[40, 100], [100, 130]])
    }

    @Test("A set whose rest can't have fit, as one made longer since, has half the time there was")
    func restTooLong() throws {
        let workout = try Workout(
            name: "",
            exercises: [row("Barbell bench press", sets: 2, rest: 300)],
        )
        let (heartRate, exercises) = try done(workout, at: [100, 200])
        #expect(seconds(heartRate.spans(of: exercises, in: workout)) == [[0, 100], [150, 200]])
    }

    @Test("With no rest, a set runs from the log before it")
    func noRest() throws {
        let workout = try Workout(
            name: "",
            exercises: [row("Barbell bench press", sets: 2, rest: 0)],
        )
        let (heartRate, exercises) = try done(workout, at: [100, 200])
        #expect(seconds(heartRate.spans(of: exercises, in: workout)) == [[0, 100], [100, 200]])
    }

    @Test("A pause is no part of a set's time")
    func pauses() throws {
        let workout = try Workout(
            name: "",
            exercises: [row("Barbell bench press", sets: 2, rest: 50)],
        )
        let (heartRate, exercises) = try done(workout, at: [100, 500]) {
            $0 = $0.pausing(at: start.addingTimeInterval(200))
                .resuming(at: start.addingTimeInterval(400))
        }
        let spans = heartRate.spans(of: exercises, in: workout)
        #expect(seconds(spans, of: 800) == [[0, 100], [150, 300]])
    }

    @Test("A set's two sides are one stretch")
    func sides() throws {
        let workout = try Workout(name: "", exercises: [row("Dumbbell row", sets: 2, rest: 60)])
        try #require(workout.setOrder.count == 4)
        let (heartRate, exercises) = try done(workout, at: [100, 150, 300, 350])
        #expect(seconds(heartRate.spans(of: exercises, in: workout)) == [[0, 150], [210, 350]])
    }

    @Test("A superset's sets follow one another, its rest only after a round")
    func supersetRounds() throws {
        var workout = try Workout(name: "", exercises: [
            row("Barbell bench press", sets: 2, rest: 60),
            row("Pull-up", sets: 2, rest: 60),
        ])
        workout.join(workout.exercises[0].id, .below)
        workout.setRestAfterRound(90, of: workout.exercises[0].id)
        let (heartRate, exercises) = try done(workout, at: [100, 200, 400, 500])
        let spans = heartRate.spans(of: exercises, in: workout)
        #expect(seconds(spans) == [[0, 100], [100, 200], [290, 400], [400, 500]])
        #expect(spans.map(\.exercise) == workout.setOrder.map { set in
            workout.exercises.first { $0.id == set.row }?.exercise.id ?? ""
        })
    }

    @Test("An exercise gone back to has its own time again")
    func wentBack() throws {
        let workout = try Workout(name: "", exercises: [
            row("Barbell bench press", sets: 2, rest: 50),
            row("Pull-up", sets: 1, rest: 50),
        ])
        let order = workout.setOrder
        let (heartRate, exercises) = try done(
            workout, [order[0], order[2], order[1]], at: [100, 300, 500],
        )
        let spans = heartRate.spans(of: exercises, in: workout)
        #expect(spans.map(\.set.row) == [order[0], order[2], order[1]].map(\.row))
        #expect(seconds(spans) == [[0, 100], [150, 300], [350, 500]])
    }

    @Test("With its workout gone, a rest is the exercise's own")
    func deletedWorkout() throws {
        let bench = try row("Barbell bench press", sets: 2, rest: 10)
        let workout = Workout(name: "", exercises: [bench])
        let (heartRate, exercises) = try done(workout, at: [100, 900])
        let own = bench.exercise.defaultRest(for: bench.plan.target)
        #expect(
            seconds(heartRate.spans(of: exercises, in: nil)) == [[0, 100], [100 + own, 900]],
        )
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
