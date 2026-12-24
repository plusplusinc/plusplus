import Foundation
import Testing
@testable import WorkoutStore

@Suite("A muscle group's own screen: what was done for it, and its words")
struct GroupDetailTests {
    private typealias Fixture = LogFixture

    private func detail(
        of group: MuscleGroup = .core,
        _ workoutSessions: [WorkoutSession] = [],
        in list: ExerciseList = .builtIn,
    ) -> GroupDetail {
        WorkoutLog(workoutSessions: workoutSessions).detail(
            of: group,
            in: list,
            now: Fixture.now,
            calendar: Fixture.calendar,
        )
    }

    @Test("It lists the group's exercises by workout, newest first, adding up to Balance's sets")
    func workouts() {
        let sessions = [
            Fixture.workoutSession(daysAgo: 0, [
                Fixture.set("pull-up", .reps(5)),
                Fixture.set("plank", round: 1, .time(seconds: 30)),
                Fixture.set("plank", round: 2, .time(seconds: 30)),
                Fixture.set("side-plank", round: 1, .time(seconds: 30), side: .left),
                Fixture.set("side-plank", round: 1, .time(seconds: 30), side: .right),
            ]),
            Fixture.workoutSession(daysAgo: 1, [Fixture.set("pull-up", .reps(5))]),
            Fixture.workoutSession(daysAgo: 27, [
                Fixture.set("plank", .time(seconds: 30), name: "Plank"),
            ]),
            Fixture.workoutSession(daysAgo: 28, [Fixture.set("plank", .time(seconds: 30))]),
        ]
        let core = detail(sessions)
        #expect(core.workouts.map(\.id) == [sessions[0].id, sessions[2].id])
        #expect(core.workouts.map { $0.exercises.map(\.id) } == [
            ["plank", "side-plank"],
            ["plank"],
        ])
        #expect(core.workouts[0].exercises.map { $0.setsText(locale: Fixture.locale) }
            == ["2 sets", "1 set"])
        let balance = WorkoutLog(workoutSessions: sessions)
            .balance(in: .builtIn, now: Fixture.now, calendar: Fixture.calendar)
        #expect(core.recency == balance.groups.first { $0.group == .core })
        #expect(core.recency.summaryText(locale: Fixture.locale) == "4 sets · Last trained today")
        #expect(detail().recency.summaryText(locale: Fixture.locale) == "0 sets · Not trained yet")
        #expect(detail().workouts.isEmpty)
        let spoken = core.workouts[1].spokenText(
            name: "Upper",
            locale: Fixture.locale,
            calendar: Fixture.calendar,
        )
        #expect(spoken == "Upper, Sunday, October 25. Plank, 1 set")
    }
}
