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

    @Test("A fresh reading shows its number; one gone stale shows none, never waiting again")
    func reading() {
        let start = Self.read - 60
        let reading = HeartRate(beatsPerMinute: 124, at: Self.read)
        let shown = { (now: Date) in
            HeartRate.shown(reading, startedAt: start, at: now, locale: Self.locale)
        }
        #expect(shown(Self.read + 5) == .reading("124"))
        #expect(shown(Self.read + 31) == .noReading)
    }

    @Test("Waiting from the workout's start until its first reading, under the limit")
    func waiting() {
        let start = Self.read
        #expect(HeartRate.shown(nil, startedAt: start, at: start) == .waiting)
        #expect(HeartRate.shown(nil, startedAt: start, at: start + 14) == .waiting)
        #expect(HeartRate
            .shown(nil, startedAt: start, at: start + HeartRate.waitsFor) == .noReading)
        // The last workout's reading is not this one's.
        let earlier = HeartRate(beatsPerMinute: 124, at: start - 1)
        #expect(HeartRate.shown(earlier, startedAt: start, at: start + 5) == .waiting)
        let first = HeartRate(beatsPerMinute: 124, at: start + 5)
        #expect(
            HeartRate.shown(first, startedAt: start, at: start + 6, locale: Self.locale)
                == .reading("124"),
        )
    }

    @Test("No reading after the limit shows none")
    func noReading() {
        let start = Self.read
        #expect(HeartRate.shown(nil, startedAt: start, at: start + 60) == .noReading)
    }

    @Test("The time page's bar fills by the share of sets done, its count under it")
    func setsDone() {
        let (live, now) = WatchFixture.chestDay.live
        let page = live.watchTimePage(at: now, locale: Self.locale)
        // Its dumbbell row's left and right count as one set.
        #expect(page.doneShare == 4.0 / 15)
        #expect(page.count == "4 of 15 sets")
        #expect(page.progress == "4 of 15 sets done")
    }

    @Test("Before any set, the bar is empty")
    func noneDone() {
        let (live, now) = WatchFixture.startIn.live
        let page = live.watchTimePage(at: now, locale: Self.locale)
        #expect(page.doneShare == 0)
        #expect(page.count == "0 of 3 sets")
    }
}
