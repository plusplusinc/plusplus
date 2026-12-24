import Foundation
import Testing
@testable import WorkoutStore

@Suite("A muscle group's own screen: its weeks and its workouts")
struct GroupDetailTests {
    private typealias Fixture = LogFixture

    private func detail(
        of group: MuscleGroup = .core,
        _ workoutSessions: [WorkoutSession] = [],
        workouts: [Workout] = [],
        in list: ExerciseList = .builtIn,
    ) -> GroupDetail {
        WorkoutLog(workoutSessions: workoutSessions).detail(
            of: group,
            workouts: workouts,
            in: list,
            now: Fixture.now,
            calendar: Fixture.calendar,
        )
    }

    private func workout(_ name: String, _ ids: [String]) throws -> Workout {
        try Workout(name: name, exercises: ids.map { id in
            try WorkoutExercise(
                exercise: #require(Exercise.builtIn(id: id)),
                weightUnit: .pounds,
            )
        })
    }

    @Test("Each week counts its own sets, a per-side round once, and they add up to Balance's")
    func weeks() {
        // Now is Saturday, November 21, the last day of its week.
        let sessions = [
            Fixture.workoutSession(daysAgo: 0, [
                Fixture.set("plank", round: 1, .time(seconds: 30)),
                Fixture.set("pull-up", .reps(5)),
            ]),
            Fixture.workoutSession(daysAgo: 6, [
                Fixture.set("side-plank", round: 1, .time(seconds: 30), side: .left),
                Fixture.set("side-plank", round: 1, .time(seconds: 30), side: .right),
            ]),
            Fixture.workoutSession(daysAgo: 7, [Fixture.set("plank", .time(seconds: 30))]),
            Fixture.workoutSession(daysAgo: 27, [Fixture.set("plank", .time(seconds: 30))]),
            Fixture.workoutSession(daysAgo: 28, [Fixture.set("plank", .time(seconds: 30))]),
        ]
        let core = detail(sessions)
        #expect(core.weeks.map(\.sets) == [1, 0, 1, 2])
        #expect(core.weeks.map(\.isThisWeek) == [false, false, false, true])
        let balance = WorkoutLog(workoutSessions: sessions)
            .balance(in: .builtIn, now: Fixture.now, calendar: Fixture.calendar)
        #expect(core.recency == balance.groups.first { $0.group == .core })
        #expect(core.recency.summaryText(locale: Fixture.locale) == "4 sets · Last trained today")
        #expect(detail().recency.summaryText(locale: Fixture.locale) == "0 sets · Not trained yet")
        let labels = core.weeks.map {
            $0.labelText(locale: Fixture.locale, calendar: Fixture.calendar)
        }
        #expect(labels == ["Oct 25", "Nov 1", "Nov 8", "This week"])
        #expect(core.weeks[2].spokenText(locale: Fixture.locale, calendar: Fixture.calendar)
            == "Week of November 8, 1 set")
    }

    @Test("A workout is listed with its exercises for the group, each once; others are left out")
    func workoutsTraining() throws {
        let core = try detail(workouts: [
            workout("A", ["pull-up"]),
            workout("B", ["plank", "pull-up", "side-plank", "plank"]),
            workout("C", ["plank"]),
        ])
        #expect(core.workouts.map(\.workout.name) == ["B", "C"])
        #expect(core.workouts.first?.exercisesText(locale: Fixture.locale) == "Plank, Side plank")
    }

    @Test("The soonest up comes first, then those on no day, a tie in the list's order")
    func soonestFirst() throws {
        let workouts = try detail(workouts: ["A", "B", "C", "D", "E"].map {
            try workout($0, ["plank"])
        }).workouts
        let days = [
            workouts[1].id: Fixture.now,
            workouts[2].id: Date.distantPast,
            workouts[4].id: Fixture.now,
        ]
        #expect(workouts.soonestFirst { days[$0] }.map(\.workout.name) == ["C", "B", "E", "A", "D"])
    }

    @Test("The words fit each group: an arm workout, a leg exercise, and \"back exercises\"")
    func words() {
        #expect(MuscleGroup.core.workoutsTitle == "Workouts with core")
        #expect(MuscleGroup.back.workoutsTitle == "Workouts with back exercises")
        #expect(MuscleGroup.arms.createWorkoutTitle == "Create an arm workout")
        #expect(MuscleGroup.shoulders.noWorkoutsText
            == "None of your workouts have a shoulder exercise.")
        #expect(MuscleGroup.legs.createWorkoutTitle == "Create a leg workout")
    }
}
