import Foundation
import Testing
@testable import WorkoutRules

@Suite("How Log reads")
struct WorkoutLogTextTests {
    private typealias Fixture = LogFixture
    private let locale = LogFixture.locale

    private func plain(_ text: String?) -> String? {
        text?.replacing("\u{00A0}", with: " ").replacing("\u{2060}", with: "")
    }

    @Test("A figure: reps with weight, reps alone, a time, a pair's weight per side")
    func figures() {
        func figure(_ target: SetTarget, _ weight: Weight?, load: Load?) -> String {
            Fixture.workoutSession(daysAgo: 0, [Fixture.set("a", target, weight)])
                .loggedExercises(in: .builtIn)[0].rounds[0].figure(load: load, locale: locale)
        }
        let fifty = Fixture.pounds(50)
        #expect(plain(figure(.reps(10), fifty, load: .bar)) == "10 × 50 lb")
        #expect(plain(figure(.reps(10), fifty, load: .pair)) == "10 × 50 lb/side")
        // Joined, so no line breaks after the slash.
        #expect(figure(.reps(10), fifty, load: .pair).hasSuffix("lb\u{2060}/\u{2060}side"))
        #expect(plain(figure(.reps(10), nil, load: nil)) == "10 reps")
        #expect(figure(.time(seconds: 60), nil, load: nil) == "1m")
        #expect(plain(figure(.time(seconds: 45), fifty, load: .bar)) == "45s × 50 lb")
        #expect(SetNumbers(target: .reps(10), weight: fifty).spokenFigure(
            load: .pair,
            locale: locale,
        )
            == "10 reps at 50 pounds per side")
    }

    @Test("A set done a side at a time reads both, and both spoken")
    func sides() {
        let sides = Fixture.workoutSession(daysAgo: 0, [
            Fixture.set("side-plank", .time(seconds: 48), planned: .time(seconds: 60), side: .left),
            Fixture.set("side-plank", .time(seconds: 60), side: .right),
        ]).loggedExercises(in: .builtIn)[0]
        #expect(sides.rounds[0].figure(load: nil, locale: locale) == "48s/1m")
        #expect(sides.rounds[0].spokenFigure(load: nil, locale: locale)
            == "left 48 seconds, right 1 minute")
    }

    @Test("How long it took reads in minutes alone in its workout's menu, over an hour too")
    func minutes() {
        var workoutSession = Fixture.workoutSession(daysAgo: 2, [])
        #expect(workoutSession.minutesText(locale: locale) == "51 min")
        workoutSession.endedAt = workoutSession.startedAt.addingTimeInterval(65 * 60)
        #expect(workoutSession.minutesText(locale: locale) == "65 min")
        #expect(workoutSession.lengthText(locale: locale) == "1 hr 5 min")
    }

    @Test("In the bar a length is as short as it goes, and VoiceOver hears it in full", arguments: [
        (40, "40m", "40 minutes"), (60, "1h", "1 hour"), (65, "1h 5m", "1 hour, 5 minutes"),
    ])
    func shortLength(minutes: Int, short: String, spoken: String) {
        let length = Duration.seconds(minutes * 60)
        #expect(length.shortLength(locale: locale) == short)
        #expect(length.spokenLength(locale: locale) == spoken)
    }

    @Test("Each row reads to VoiceOver as one sentence")
    func spokenRows() {
        let calendar = Fixture.calendar
        let workoutSession = Fixture.workoutSession(daysAgo: 2, [
            Fixture.set("pull-up", round: 1, .reps(8)),
            Fixture.set("pull-up", round: 2, .reps(6)),
        ])
        #expect(workoutSession.spokenLogLine(now: Fixture.now, locale: locale, calendar: calendar)
            == "Thursday, November 19, 51 minutes")
        #expect(Fixture.workoutSession(daysAgo: 0, [])
            .spokenLogLine(now: Fixture.now, locale: locale, calendar: calendar)
            == "Today, 51 minutes")
        #expect(workoutSession.spokenDay(locale: locale, calendar: calendar)
            == "Thursday, November 19")
        let pullUp = workoutSession.loggedExercises(in: .builtIn)[0]
        #expect(pullUp.spoken(locale: locale) == "Name. 2 sets: 8 and 6 reps")
    }

    @Test("A workout's line: its day and length; its day alone, for Delete's alert")
    func workoutSessionLine() {
        let workoutSession = Fixture.workoutSession(daysAgo: 2, [])
        let calendar = Fixture.calendar
        #expect(workoutSession.dayText(locale: locale, calendar: calendar) == "Thu, Nov 19")
        #expect(workoutSession.logParts(now: Fixture.now, locale: locale, calendar: calendar)
            == ["Thu, Nov 19", "51 min"])
    }
}
