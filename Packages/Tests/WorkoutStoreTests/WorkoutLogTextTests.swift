import Foundation
import Testing
@testable import WorkoutStore

@Suite("How Log reads")
struct WorkoutLogTextTests {
    private typealias Fixture = LogFixture
    private let locale = LogFixture.locale

    private func plain(_ text: String?) -> String? {
        text?.replacing("\u{00A0}", with: " ").replacing("\u{2060}", with: "")
    }

    @Test("A figure: reps with weight, reps alone, a time, a pair's weight per side")
    func figures() {
        let fifty = TopSet(SetNumbers(target: .reps(10), weight: Fixture.pounds(50)))
        #expect(plain(fifty.figure(load: .bar, locale: locale)) == "10 × 50 lb")
        #expect(plain(fifty.figure(load: .pair, locale: locale)) == "10 × 50 lb/side")
        // Joined, so no line breaks after the slash.
        #expect(fifty.figure(load: .pair, locale: locale).hasSuffix("lb\u{2060}/\u{2060}side"))
        let ten = TopSet(SetNumbers(target: .reps(10), weight: nil))
        #expect(ten.figure(load: nil, locale: locale) == "10")
        let minute = TopSet(SetNumbers(target: .time(seconds: 60), weight: nil))
        #expect(minute.figure(load: nil, locale: locale) == "1:00")
        #expect(fifty.spokenFigure(load: .pair, locale: locale)
            == "10 reps at 50 pounds per side")
    }

    @Test("A change in a row's few words, only up or down, and in an opened one's sentence")
    func changes() {
        let changes: [(change: Change, texts: [String?])] = [
            (.up(.weight(Fixture.pounds(15))), ["up 15 lb", "15 lb more than last time"]),
            (.up(.reps(1)), ["up 1 rep", "1 rep more than last time"]),
            (.up(.seconds(15)), ["up 15s", "15s more than last time"]),
            (.down(.weight(Fixture.pounds(10))), ["down 10 lb", "10 lb less than last time"]),
            (.down(.reps(2)), ["down 2 reps", "2 reps fewer than last time"]),
            (.same, [nil, "Same as last time"]),
            (.first, [nil, "First time"]),
            (.changed, [nil, nil]),
        ]
        for (change, texts) in changes {
            #expect([
                plain(change.note(locale: locale)?.text),
                plain(change.sentence(locale: locale)),
            ] == texts, "\(change)")
        }
        #expect(Change.up(.seconds(15)).note(locale: locale)?.against == .more)
        #expect(Change.down(.seconds(15)).note(locale: locale)?.against == .less)
    }

    @Test("A set done a side at a time reads both, and both spoken")
    func sides() {
        let sides = Fixture.workoutSession(daysAgo: 0, [
            Fixture.set("side-plank", .time(seconds: 48), planned: .time(seconds: 60), side: .left),
            Fixture.set("side-plank", .time(seconds: 60), side: .right),
        ]).loggedExercises(in: .builtIn)[0]
        #expect(sides.rounds[0].figure(load: nil, locale: locale) == "0:48/1:00")
        #expect(sides.rounds[0].spokenFigure(load: nil, locale: locale)
            == "left 48 seconds, right 1 minute")
    }

    @Test("Each row reads to VoiceOver as one sentence")
    func spokenRows() {
        let calendar = Fixture.calendar
        let workoutSession = Fixture.workoutSession(daysAgo: 2, [
            Fixture.set("pull-up", round: 1, .reps(8)),
            Fixture.set("pull-up", round: 2, .reps(6)),
        ])
        #expect(workoutSession.spokenLogLine(locale: locale, calendar: calendar)
            == "Thursday, November 19, 51 minutes")
        let pullUp = workoutSession.loggedExercises(in: .builtIn)[0]
        #expect(pullUp.spoken(
            change: .up(.reps(2)),
            showsPlan: true,
            locale: locale,
        ) == "Name. Up 2 reps. 2 sets: 8 and 6 reps")
        #expect(Change.same.spokenText(locale: locale) == "Same as last time")
    }

    @Test("A workout's line: its day and length; its day alone, for Delete's alert")
    func workoutSessionLine() {
        let workoutSession = Fixture.workoutSession(daysAgo: 2, [])
        let calendar = Fixture.calendar
        #expect(workoutSession.dayText(locale: locale, calendar: calendar) == "Thu, Nov 19")
        #expect(workoutSession.logLine(locale: locale, calendar: calendar)
            == "Thu, Nov 19 · 51 min")
    }
}
