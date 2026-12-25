import Foundation
import Testing
@testable import WorkoutStore

/// The heart rate the Live Activity carries, and when an old one goes.
extension WorkoutActivityTests {
    private static func reading(_ beats: Double = 124.4, at date: Date) -> HeartRate {
        HeartRate(beatsPerMinute: beats, at: date)
    }

    private static func heartRate(
        _ live: LiveWorkout,
        _ reading: HeartRate?,
        at now: Date,
    ) throws -> Int? {
        try #require(live.activityState(at: now, heartRate: reading, locale: locale)).heartRate
    }

    @Test("A fresh heart rate shows in whole beats, on a set, resting, and paused")
    func freshHeartRate() throws {
        for fixture in [WatchFixture.set, .resting, .timed, .paused] {
            let (live, now) = fixture.live
            let read = Self.reading(at: now - 2)
            #expect(try Self.heartRate(live, read, at: now) == 124, "\(fixture)")
        }
    }

    @Test("None shows with no reading, one gone stale, or one from before the workout")
    func noHeartRate() throws {
        let (live, now) = WatchFixture.set.live
        #expect(try Self.heartRate(live, nil, at: now) == nil)
        let read = Self.reading(at: now)
        #expect(try Self.heartRate(live, read, at: read.stale) == nil)
        let earlier = Self.reading(at: live.heartRateStart - 1)
        #expect(try Self.heartRate(live, earlier, at: now) == nil)
    }

    @Test("After the last set none shows, one logged by its count running out included")
    func noHeartRateFinishing() throws {
        let (logged, now) = WatchFixture.allLogged.live
        let read = Self.reading(at: now)
        #expect(try Self.heartRate(logged, read, at: now) == nil)
        #expect(logged.activityStaleDate(after: now, heartRate: read) == nil)
        #expect(logged.activityWake(after: now, heartRate: read) == nil)

        let workout = try Workout(name: "Core", exercises: [
            Self.row("plank", sets: 1, .time(seconds: 30), rest: 30),
        ])
        let (live, _) = WatchFixture.run(workout, sets: 0, then: 0)
        let end = try live.workoutSession.date(ofClock: #require(live.timedSet).endClock)
        let last = Self.reading(at: end)
        #expect(try Self.heartRate(live, last, at: end + 1) == nil)
        #expect(live.activityStaleDate(after: end + 1, heartRate: last) == nil)
    }

    @Test("What a timed set's count leaves carries no heart rate, though the count's state does")
    func noHeartRateWhenCountEnds() throws {
        let (live, now) = WatchFixture.timed.live
        let state = try #require(live.activityState(
            at: now,
            heartRate: Self.reading(at: now),
            locale: Self.locale,
        ))
        #expect(state.heartRate == 124)
        #expect(try #require(state.whenCountEnds.first).heartRate == nil)
    }

    @Test("With nothing due, it goes stale as the reading does, which a newer reading moves on")
    func staleWithReading() {
        for fixture in [WatchFixture.set, .paused] {
            let (live, now) = fixture.live
            let read = Self.reading(at: now - 2)
            let newer = Self.reading(at: now)
            #expect(live.activityStaleDate(after: now, heartRate: read) == read.stale)
            #expect(live.activityStaleDate(after: now, heartRate: newer) == newer.stale)
            #expect(live.activityWake(after: now, heartRate: read) == read.stale)
            #expect(live.activityStaleDate(after: now, heartRate: nil) == nil)
            #expect(live.activityStaleDate(after: read.stale, heartRate: read) == nil)
        }
    }

    @Test("With a count running, it goes stale at the count's end, and the app wakes for the first")
    func staleWithCount() throws {
        for fixture in [WatchFixture.resting, .timed] {
            // Far enough in for a reading about to go stale to be this workout's.
            let now = fixture.live.1 + 10
            let live = fixture.live.0
            let change = try #require(live.activityChange(after: now))
            let old = Self.reading(at: now - HeartRate.shownFor + 1)
            #expect(old.stale < change)
            #expect(live.activityStaleDate(after: now, heartRate: old) == change)
            #expect(live.activityWake(after: now, heartRate: old) == old.stale)
            // Read just before the count's end, the count is first.
            let late = change - 1
            let new = Self.reading(at: late)
            #expect(live.activityWake(after: late, heartRate: new) == change)
        }
    }
}
