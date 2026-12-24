import Foundation
import Testing
@testable import WorkoutStore

@Suite("A muscle group's own screen: its weeks and its words")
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

    @Test("The words fit each group: an arm workout, one workout for core")
    func words() {
        #expect(MuscleGroup.core.seeWorkoutsText(3, locale: Fixture.locale)
            == "See 3 workouts for core")
        #expect(MuscleGroup.back.seeWorkoutsText(1, locale: Fixture.locale)
            == "See 1 workout for back")
        #expect(MuscleGroup.shoulders.noWorkoutsText == "No workouts for shoulders yet.")
        #expect(MuscleGroup.arms.createWorkoutTitle == "Create an arm workout")
        #expect(MuscleGroup.legs.createWorkoutTitle == "Create a leg workout")
    }
}
