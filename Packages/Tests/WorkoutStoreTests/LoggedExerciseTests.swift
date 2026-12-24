import Foundation
import Testing
@testable import WorkoutStore

@Suite("An exercise as a workout did it")
struct LoggedExerciseTests {
    private typealias Fixture = LogFixture

    @Test("Sets group by exercise in the order first logged, a superset's included")
    func groupsInOrder() {
        let workoutSession = Fixture.workoutSession(daysAgo: 0, [
            Fixture.set("pull-up", round: 1, .reps(6)),
            Fixture.set("plank", round: 1, .time(seconds: 30)),
            Fixture.set("pull-up", round: 2, .reps(6)),
            Fixture.set("plank", round: 2, .time(seconds: 30)),
        ])
        let exercises = workoutSession.loggedExercises(in: .builtIn)
        #expect(exercises.map(\.id) == ["pull-up", "plank"])
        #expect(exercises.map(\.rounds.count) == [2, 2])
    }

    @Test("An opened workout's change is from the newest workout finished before it began")
    func changeFromTimeBefore() {
        let oldest = Fixture.workoutSession(daysAgo: 6, [Fixture.set("pull-up", .reps(4))])
        let before = Fixture.workoutSession(daysAgo: 4, [Fixture.set("pull-up", .reps(6))])
        let opened = Fixture.workoutSession(daysAgo: 2, [
            Fixture.set("pull-up", .reps(8)),
            Fixture.set("plank", .time(seconds: 30)),
        ])
        let after = Fixture.workoutSession(daysAgo: 0, [Fixture.set("pull-up", .reps(10))])
        let log = WorkoutLog(workoutSessions: [oldest, after, opened, before])
        let rows = log.exercises(of: opened, in: .builtIn)
        #expect(rows.map(\.exercise.id) == ["pull-up", "plank"])
        #expect(rows.map(\.change) == [.up(.reps(2, withWeight: false)), .first])
    }

    @Test("Each exercise's change is from the newest workout with it, however far back")
    func changeFromEachNewest() {
        let log = WorkoutLog(workoutSessions: [
            Fixture.workoutSession(daysAgo: 9, [
                Fixture.set("pull-up", .reps(1)),
                Fixture.set("plank", .time(seconds: 20)),
            ]),
            Fixture.workoutSession(daysAgo: 6, [Fixture.set("push-up", .reps(12))]),
            Fixture.workoutSession(daysAgo: 4, [Fixture.set("pull-up", .reps(6))]),
        ])
        let opened = Fixture.workoutSession(daysAgo: 2, [
            Fixture.set("pull-up", .reps(8)),
            Fixture.set("plank", .time(seconds: 30)),
            Fixture.set("goblet-squat", .reps(8)),
        ])
        #expect(log.exercises(of: opened, in: .builtIn).map(\.change)
            == [.up(.reps(2, withWeight: false)), .up(.seconds(10)), .first])
    }

    @Test("One exercise in two rows reads once, with both rows' rounds")
    func twoRowsReadOnce() {
        let workoutSession = Fixture.workoutSession(daysAgo: 0, [
            Fixture.set("pull-up", round: 1, .reps(6), row: UUID()),
            Fixture.set("pull-up", round: 1, .reps(5), row: UUID()),
        ])
        let exercises = workoutSession.loggedExercises(in: .builtIn)
        #expect(exercises.count == 1)
        #expect(exercises[0].rounds.count == 2)
    }

    @Test("Left and right of a round are one round, counted as the lesser side")
    func sidesAreOneRound() {
        let workoutSession = Fixture.workoutSession(daysAgo: 0, [
            Fixture.set("side-plank", .time(seconds: 30), side: .left),
            Fixture.set(
                "side-plank",
                .time(seconds: 24),
                planned: .time(seconds: 30),
                side: .right,
            ),
        ])
        let exercise = workoutSession.loggedExercises(in: .builtIn)[0]
        #expect(exercise.rounds.count == 1)
        #expect(exercise.rounds[0].counted.numbers.target == .time(seconds: 24))
        #expect(exercise.isPerSide)
        #expect(exercise.rounds[0].ways == [.less])
    }

    @Test("A name is the logged one, else the exercise's now, else the fallback")
    func names() {
        let workoutSession = Fixture.workoutSession(daysAgo: 0, [
            Fixture.set("pull-up", .reps(6), name: "Pull-ups, old name"),
            Fixture.set("plank", .reps(6), name: nil),
            Fixture.set("gone", .reps(6), name: nil),
        ])
        let names = workoutSession.loggedExercises(in: .builtIn).map(\.name)
        #expect(names == ["Pull-ups, old name", "Plank", "Exercise"])
    }

    /// A set done at `done` against `planned`, with `timeAdded` seconds of +15 s taps.
    struct PlanCase: CustomTestStringConvertible, Sendable {
        let name: String
        let done: SetNumbers
        let planned: SetNumbers
        var timeAdded = 0
        let differs: Bool

        var testDescription: String {
            name
        }

        static let reps = SetNumbers(target: .reps(10), weight: Weight(35, .pounds))
        static let time = SetNumbers(target: .time(seconds: 30), weight: nil)

        static let all: [Self] = [
            Self(name: "more reps", done: reps.with(.reps(12)), planned: reps, differs: true),
            Self(name: "fewer reps", done: reps.with(.reps(8)), planned: reps, differs: true),
            Self(
                name: "more time",
                done: time.with(.time(seconds: 40)),
                planned: time,
                differs: true,
            ),
            Self(
                name: "less time",
                done: time.with(.time(seconds: 20)),
                planned: time,
                differs: true,
            ),
            Self(
                name: "heavier",
                done: reps.with(Weight(40, .pounds)),
                planned: reps,
                differs: true,
            ),
            Self(
                name: "lighter",
                done: reps.with(Weight(30, .pounds)),
                planned: reps,
                differs: true,
            ),
            Self(name: "as planned", done: reps, planned: reps, differs: false),
            Self(
                name: "a timed set run to its length after +15 s",
                done: time.with(.time(seconds: 45)),
                planned: time,
                timeAdded: 15,
                differs: false,
            ),
            Self(
                name: "the same weight in the other unit",
                done: SetNumbers(target: .reps(5), weight: Weight(44.0925, .pounds)),
                planned: SetNumbers(target: .reps(5), weight: Weight(20, .kilograms)),
                differs: false,
            ),
        ]
    }

    @Test(
        "A set differs from its plan by more or fewer reps, more or less time, or weight",
        arguments: PlanCase.all,
    )
    func differsFromPlan(_ planCase: PlanCase) {
        var set = LoggedSet(
            row: UUID(),
            exerciseID: "bench",
            exerciseName: nil,
            round: 1,
            side: nil,
            numbers: planCase.done,
            plannedNumbers: planCase.planned,
            loggedAt: Fixture.now,
        )
        set.timeAdded = planCase.timeAdded
        #expect(set.differsFromPlan == planCase.differs)
    }
}

extension SetNumbers {
    fileprivate func with(_ target: SetTarget) -> Self {
        Self(target: target, weight: weight)
    }

    fileprivate func with(_ weight: Weight) -> Self {
        Self(target: target, weight: weight)
    }
}
