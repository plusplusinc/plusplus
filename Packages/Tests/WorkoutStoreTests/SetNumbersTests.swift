import Foundation
import Testing
@testable import WorkoutStore

/// A set done at numbers of its own: logged at them, and a logged set's changed after, each
/// through the event both devices handle, never touching the row's plan.
@Suite("A set's own numbers")
struct SetNumbersTests {
    static func at(_ seconds: Double) -> Date {
        LiveWorkoutSituationTests.at(seconds)
    }

    /// A row of bench, 3 × 10 at 35 lb.
    static func benchRow() throws -> WorkoutExercise {
        try WorkoutExercise.builtIn("Barbell bench press") {
            $0.sets = 3
            $0.target = .reps(10)
            $0.weight = Weight(35, .pounds)
        }
    }

    /// Bench, as Start begins it.
    static func bench() throws -> LiveWorkout {
        try live(Workout(exercises: [benchRow()]))
    }

    static func live(_ workout: Workout) -> LiveWorkout {
        LiveWorkoutSituationTests.started(workout)
    }

    static func set(_ live: LiveWorkout, round: Int, side: Side? = nil) -> PlannedSet {
        PlannedSet(row: live.workout.exercises[0].id, round: round, side: side)
    }

    static let eightAt30 = SetNumbers(target: .reps(8), weight: Weight(30, .pounds))

    @Test("A set logged at its own numbers keeps the plan's beside them, and the row's plan stays")
    func logAtOwnNumbers() throws {
        let live = try Self.bench()
        let plan = live.workout.exercises[0].plannedNumbers(round: 1)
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
                    == live.workout.exercises[0].plannedNumbers(round: 1),
            )
        }
    }

    /// `live` with each set named logged in turn, 70 s apart from 10 s.
    static func logged(_ live: LiveWorkout, _ sets: [PlannedSet]) throws -> LiveWorkout {
        var live = live
        for (index, set) in sets.enumerated() {
            live = try #require(live.handling(.did(.log(set)), at: at(10 + 70 * Double(index))))
        }
        return live
    }

    @Test("A change to a logged set changes that set's numbers and nothing else")
    func changeOneSet() throws {
        let bench = try Self.bench()
        let live = try Self.logged(bench, (1 ... 3).map { Self.set(bench, round: $0) })
        let now = Self.at(160)
        let changed = try #require(live.handling(
            .did(.change(Self.set(bench, round: 2), to: Self.eightAt30)),
            at: now,
        ))
        let (before, after) = (live.workoutSession.sets, changed.workoutSession.sets)
        #expect(after.count == 3)
        #expect(after[0] == before[0])
        #expect(after[2] == before[2])
        #expect(after[1].numbers == Self.eightAt30)
        #expect(after[1].id == before[1].id)
        #expect(after[1].plannedNumbers == before[1].plannedNumbers)
        #expect(after[1].loggedAt == before[1].loggedAt)
        #expect(after[1].clockWhenLogged == before[1].clockWhenLogged)
        #expect(changed.workout == live.workout)
        #expect(changed.situation(at: now) == live.situation(at: now))
    }

    @Test("A change heard twice changes nothing more")
    func changeTwice() throws {
        let bench = try Self.bench()
        let live = try Self.logged(bench, [Self.set(bench, round: 1)])
        let change = LiveWorkoutEvent.did(.change(Self.set(bench, round: 1), to: Self.eightAt30))
        let once = try #require(live.handling(change, at: Self.at(20)))
        #expect(once.handling(change, at: Self.at(25)) == once)
    }

    /// Until this card, a change to any set not logged did nothing; the set whose turn it is now
    /// holds it (`ownNumbersLog`), so only a set still to come is refused.
    @Test("A change to a set to come, to numbers not fitting it, or once finished does nothing")
    func changeRefused() throws {
        let bench = try Self.bench()
        let live = try Self.logged(bench, [Self.set(bench, round: 1)])
        let first = Self.set(bench, round: 1)
        let refused: [LiveWorkoutAction] = [
            .change(Self.set(bench, round: 3), to: Self.eightAt30),
            .change(first, to: SetNumbers(target: .time(seconds: 30), weight: Weight(30, .pounds))),
            .change(first, to: SetNumbers(target: .reps(8), weight: nil)),
        ]
        for action in refused {
            #expect(live.applying(action, at: Self.at(20)) == live.workoutSession)
        }
        let finished = try #require(live.handling(.did(.finish), at: Self.at(30)))
        #expect(
            finished.applying(.change(first, to: Self.eightAt30), at: Self.at(40))
                == finished.workoutSession,
        )
    }

    @Test("One side of a set changes alone")
    func oneSide() throws {
        let row = try WorkoutExercise.builtIn("Dumbbell row") { $0.weight = Weight(25, .pounds) }
        let rows = Self.live(Workout(exercises: [row]))
        let (left, right) = (
            Self.set(rows, round: 1, side: .left),
            Self.set(rows, round: 1, side: .right),
        )
        let live = try Self.logged(rows, [left, right])
        let changed = try #require(live.handling(
            .did(.change(left, to: Self.eightAt30)),
            at: Self.at(100),
        ))
        #expect(changed.workoutSession.sets.map(\.numbers) == [
            Self.eightAt30,
            live.workoutSession.sets[1].numbers,
        ])
    }
}
