import Foundation
import Testing
@testable import WorkoutStore

@Suite("Balance: every group's sets, and the groups not worked lately")
struct WorkoutBalanceTests {
    private typealias Fixture = LogFixture

    private func balance(
        _ workoutSessions: [WorkoutSession],
        in list: ExerciseList = .builtIn,
    ) -> Balance {
        WorkoutLog(workoutSessions: workoutSessions)
            .balance(in: list, now: Fixture.now, calendar: Fixture.calendar)
    }

    private func core(_ daysAgo: Int) -> WorkoutSession {
        Fixture.workoutSession(daysAgo: daysAgo, [Fixture.set("plank", .time(seconds: 30))])
    }

    private func group(_ group: MuscleGroup, in balance: Balance) -> GroupRecency? {
        balance.groups.first { $0.group == group }
    }

    private func missed(_ balance: Balance) -> [MuscleGroup] {
        balance.groups.filter(\.isMissed).map(\.group)
    }

    @Test("A group worked 13 days ago is not missed, and 14 is")
    func twoWeeks() {
        #expect(!missed(balance([core(13)])).contains(.core))
        #expect(missed(balance([core(14)])).contains(.core))
    }

    @Test("A group counts its sets since the period's first day, a per-side round once")
    func setCounts() {
        let sides = Fixture.workoutSession(daysAgo: 3, [
            Fixture.set("plank", round: 1, .time(seconds: 30), side: .left),
            Fixture.set("plank", round: 1, .time(seconds: 30), side: .right),
            Fixture.set("plank", round: 2, .time(seconds: 30), side: .left),
        ])
        let balance = balance([core(1), sides, core(27), core(28)])
        #expect(group(.core, in: balance)?.sets == 4)
        #expect(group(.chest, in: balance)?.sets == 0)
        #expect(balance.mostSets == 4)
        #expect(group(.core, in: balance)?.spokenText(locale: Fixture.locale)
            == "Core, 4 sets")
        #expect(group(.chest, in: balance)?.spokenText(locale: Fixture.locale)
            == "Chest, 0 sets")
    }

    @Test("A group says when it was last trained, before the period too, or that it never was")
    func lastTrained() {
        func text(_ daysAgo: Int) -> String? {
            group(.core, in: balance([core(daysAgo)]))?.lastTrainedText(locale: Fixture.locale)
        }
        #expect(text(0) == "Last trained today")
        #expect(text(1) == "Last trained yesterday")
        #expect(text(40) == "Last trained 40 days ago")
        #expect(group(.chest, in: balance([core(1)]))?.lastTrainedText(locale: Fixture.locale)
            == "Not trained yet")
    }

    @Test("The workouts that train a group run most sets first, ties in list order, others out")
    func workoutsTraining() throws {
        func workout(_ name: String, _ rows: [(String, Int)]) throws -> Workout {
            try Workout(name: name, exercises: rows.map { id, sets in
                var row = try WorkoutExercise(
                    exercise: #require(Exercise.builtIn(id: id)),
                    weightUnit: .pounds,
                )
                row.plan.sets = sets
                return row
            })
        }
        let workouts = try [
            workout("A", [("plank", 2)]),
            workout("B", [("pull-up", 4)]),
            // A side at a time, a round counts once, as Balance counts it.
            workout("C", [("side-plank", 3), ("plank", 2), ("pull-up", 1)]),
            workout("D", [("plank", 2)]),
        ]
        let core = workouts.training(.core)
        #expect(core.map(\.workout.name) == ["C", "A", "D"])
        #expect(core.map(\.sets) == [5, 2, 2])
        #expect(core.first?.setsText(locale: Fixture.locale) == "5 sets")
        #expect(workouts.training(.chest).isEmpty)
    }

    @Test("Groups run fewest sets first, ties in declaration order")
    func order() {
        let workoutSession = Fixture.workoutSession(daysAgo: 1, [
            Fixture.set("plank", round: 1, .reps(5)),
            Fixture.set("plank", round: 2, .reps(5)),
            Fixture.set("pull-up", .reps(5)),
        ])
        #expect(balance([workoutSession]).groups.map(\.group)
            == [.chest, .shoulders, .arms, .legs, .back, .core])
        #expect(balance([]).groups.map(\.group) == MuscleGroup.allCases)
        #expect(balance([]).mostSets == 0)
    }

    @Test("A created exercise counts toward each group it checks, a gone one toward none")
    func createdAndGone() {
        let created = CreatedExercise(name: "Thing", muscleGroups: [.chest, .back])
        let list = ExerciseList(created: [created])
        let workoutSessions = [
            Fixture.workoutSession(daysAgo: 1, [Fixture.set(created.id, .reps(5))]),
            Fixture.workoutSession(daysAgo: 1, [Fixture.set("gone", .reps(5))]),
        ]
        let balance = balance(workoutSessions, in: list)
        #expect(missed(balance).sorted { $0.rawValue < $1.rawValue }
            == [.arms, .core, .legs, .shoulders])
        #expect(group(.back, in: balance)?.sets == 1)
    }
}
