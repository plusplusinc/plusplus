import Foundation
import Testing
@testable import WorkoutStore

/// A set done at numbers of its own: logged at them, and a logged set's changed after, each
/// through the event both devices handle, never touching the row's plan.
@Suite("A set's own numbers")
struct SetNumbersTests {
    static let start = Date(timeIntervalSinceReferenceDate: 1000)

    static func at(_ seconds: Double) -> Date {
        start.addingTimeInterval(seconds)
    }

    /// Bench, 3 × 10 at 35 lb, as Start begins it.
    static func bench() throws -> LiveWorkout {
        let row = try WorkoutExercise.builtIn("Barbell bench press") {
            $0.sets = 3
            $0.target = .reps(10)
            $0.weight = Weight(35, .pounds)
        }
        return live(Workout(exercises: [row]))
    }

    static func live(_ workout: Workout) -> LiveWorkout {
        LiveWorkout(
            workout: workout,
            workoutSession: WorkoutSession(
                workoutID: workout.id,
                workoutName: "Test",
                startedAt: start,
            ),
        )
    }

    static func set(_ live: LiveWorkout, round: Int, side: Side? = nil) -> PlannedSet {
        PlannedSet(row: live.workout.exercises[0].id, round: round, side: side)
    }

    static let eightAt30 = SetNumbers(target: .reps(8), weight: Weight(30, .pounds))

    @Test("A set logged at its own numbers keeps the plan's beside them, and the row's plan stays")
    func logAtOwnNumbers() throws {
        let live = try Self.bench()
        let plan = live.workout.exercises[0].plannedNumbers
        let logged = try #require(live.handling(
            .did(.log(Self.set(live, round: 1), done: Self.eightAt30)),
            at: Self.at(10),
        ))
        let first = try #require(logged.workoutSession.sets.first)
        #expect(first.numbers == Self.eightAt30)
        #expect(first.plannedNumbers == plan)
        #expect(first.differsFromPlan)
        #expect(logged.workout == live.workout)

        let next = try #require(logged.handling(
            .did(.log(Self.set(live, round: 2))),
            at: Self.at(80),
        ))
        #expect(next.workoutSession.sets.last?.numbers == plan)
    }

    @Test("Numbers that do not fit the set log it at its plan")
    func misfitLogsThePlan() throws {
        let bench = try Self.bench()
        let push = try Self.live(Workout(exercises: [WorkoutExercise.builtIn("Push-up")]))
        let cases: [(LiveWorkout, SetNumbers)] = [
            (bench, SetNumbers(target: .time(seconds: 30), weight: Weight(35, .pounds))),
            (bench, SetNumbers(target: .reps(8), weight: nil)),
            (push, SetNumbers(target: .reps(8), weight: Weight(10, .pounds))),
        ]
        for (live, done) in cases {
            let logged = try #require(live.handling(
                .did(.log(Self.set(live, round: 1), done: done)),
                at: Self.at(10),
            ))
            #expect(logged.workoutSession.sets.count == 1)
            #expect(
                logged.workoutSession.sets.first?.numbers
                    == live.workout.exercises[0].plannedNumbers,
            )
        }
    }
}
