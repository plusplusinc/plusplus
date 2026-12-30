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
        #expect(shown(Self.read + 5) == .reading("124", beats: 124))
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
                == .reading("124", beats: 124),
        )
    }

    @Test("The wait runs from Start, through the first \"Start in\", not from when the time starts")
    func waitsFromStart() {
        let start = WatchFixture.start
        // In "Start in", on the first set, and with it logged: the same moment, Start's.
        for (sets, then) in [(0, 2.0), (0, 8), (1, 1)] {
            let (live, now) = WatchFixture.run(WatchFixture.benchWorkout, sets: sets, then: then)
            #expect(live.heartRateStart == start)
            let shown = { HeartRate.shown($0, startedAt: live.heartRateStart, at: $1) }
            #expect(shown(nil, start + 14) == .waiting)
            #expect(shown(nil, start + 15) == .noReading)
            // One read during "Start in" is this workout's.
            #expect(shown(HeartRate(beatsPerMinute: 99, at: start + 3), now) == .reading(
                "99",
                beats: 99,
            ))
        }
    }

    @Test("A \"Start in\" begun with the time already running waits from the time's start")
    func waitsFromTimeRunning() {
        var live = LiveWorkout(
            workout: WatchFixture.benchWorkout,
            workoutSession: WorkoutSession(
                workoutID: WatchFixture.benchWorkout.id,
                workoutName: "",
                startedAt: Self.read,
            ),
        )
        live.workoutSession = live.landingStart(at: Self.read + 5)
        #expect(live.heartRateStart == Self.read)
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
