import Foundation
import Testing
@testable import WorkoutStore

@Suite("An exercise's own screen: every time it was done")
struct ExerciseRecordTests {
    private typealias Fixture = LogFixture

    private func plank(_ workoutSessions: [WorkoutSession]) throws -> ExerciseRecord {
        try WorkoutLog(workoutSessions: workoutSessions).record(
            of: #require(Exercise.builtIn(id: "plank")),
            in: .builtIn,
            now: Fixture.now,
            calendar: Fixture.calendar,
        )
    }

    @Test("Each time is listed newest first, with its change from the time before")
    func times() throws {
        let first = Fixture.workoutSession(
            daysAgo: 40,
            [Fixture.set("plank", .time(seconds: 30), name: "Plank")],
            name: "",
        )
        let short = Fixture.set(
            "plank",
            round: 2,
            .time(seconds: 40),
            planned: .time(seconds: 45),
            name: "Plank",
        )
        let latest = Fixture.workoutSession(
            daysAgo: 2,
            [Fixture.set("plank", .time(seconds: 45), name: "Plank"), short],
            name: "Full body",
        )
        let other = Fixture.workoutSession(daysAgo: 1, [Fixture.set("pull-up", .reps(5))])
        let record = try plank([first, latest, other])
        #expect(record.summaryText(locale: Fixture.locale) == "2 sets · Last done 2 days ago")
        let days = record.times.map {
            $0.dayText(locale: Fixture.locale, calendar: Fixture.calendar)
        }
        #expect(days == ["Thu, Nov 19", "Mon, Oct 12"])
        #expect(record.times.map { $0.change.text(locale: Fixture.locale) }
            == ["+0:15", "First time"])
        #expect(record.times.map { $0.detailText(locale: Fixture.locale) }
            == ["Full body. Last set planned at 0:45.", nil])
        #expect(record.times.last?.spokenText(
            locale: Fixture.locale,
            calendar: Fixture.calendar,
        ) == "Monday, October 12. Plank. First time. 1 set: 30 seconds")
    }

    @Test("One never done says so, with no times")
    func neverDone() throws {
        let record = try plank([])
        #expect(record.summaryText(locale: Fixture.locale) == "0 sets · Not done yet")
        #expect(record.times.isEmpty)
    }
}
