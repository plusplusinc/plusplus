import Foundation
import Testing
@testable import WorkoutStore

/// The heart rate the Watch shows, and the time page's sets done.
@Suite("Heart rate and sets done")
struct HeartRateTests {
    static let locale = Locale(identifier: "en_US")
    static let read = Date(timeIntervalSinceReferenceDate: 820_000_000)

    @Test("A reading shows as a whole number while fresh")
    func fresh() {
        let reading = HeartRate(beatsPerMinute: 123.6, at: Self.read)
        #expect(reading.shown(at: Self.read, locale: Self.locale) == "124")
        #expect(reading.shown(at: Self.read + HeartRate.shownFor, locale: Self.locale) == "124")
    }

    @Test("A reading older than it is shown for shows no number: the outline alone")
    func stale() {
        let reading = HeartRate(beatsPerMinute: 124, at: Self.read)
        #expect(reading.shown(at: Self.read + HeartRate.shownFor + 1, locale: Self.locale) == nil)
    }

    @Test("Fresh, stale, or no reading at all: the number only while fresh")
    func states() {
        let reading = HeartRate(beatsPerMinute: 124, at: Self.read)
        #expect(HeartRate.shown(reading, at: Self.read + 5, locale: Self.locale) == "124")
        #expect(HeartRate.shown(reading, at: Self.read + 31, locale: Self.locale) == nil)
        #expect(HeartRate.shown(nil, at: Self.read, locale: Self.locale) == nil)
    }

    @Test("The time page's bar fills by the share of sets done, its count under it")
    func setsDone() {
        let (live, now) = WatchFixture.chestDay.live
        let page = live.watchTimePage(at: now, locale: Self.locale)
        // Its dumbbell row counts a set a side.
        #expect(page.doneShare == 4.0 / 18)
        #expect(page.count == "4 of 18 sets")
        #expect(page.progress == "4 of 18 sets done")
    }

    @Test("Before any set, the bar is empty")
    func noneDone() {
        let (live, now) = WatchFixture.startIn.live
        let page = live.watchTimePage(at: now, locale: Self.locale)
        #expect(page.doneShare == 0)
        #expect(page.count == "0 of 3 sets")
    }
}
