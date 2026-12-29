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
        #expect(logged.activityUpdate(at: now, heartRate: read)?.staleDate == nil)
        #expect(logged.activityUpdate(at: now, heartRate: read)?.wake == nil)

        let workout = try Workout(name: "Core", exercises: [
            Self.row("plank", sets: 1, .time(seconds: 30), rest: 30),
        ])
        let (live, _) = WatchFixture.run(workout, sets: 0, then: 0)
        let end = try live.workoutSession.date(ofClock: #require(live.timedSet).endClock)
        let last = Self.reading(at: end)
        #expect(try Self.heartRate(live, last, at: end + 1) == nil)
        #expect(live.activityUpdate(at: end + 1, heartRate: last)?.staleDate == nil)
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

    @Test("Once read, the card keeps the heart rate's line, stale, relaunched, or a count over")
    func keepsLine() throws {
        let (live, now) = WatchFixture.timed.live
        func had(_ reading: HeartRate?, before: Bool = false, at date: Date) throws -> [Bool] {
            let state = try #require(live.activityUpdate(
                at: date,
                heartRate: reading,
                hadHeartRate: before,
            )).state
            return [state.hadHeartRate] + state.whenCountEnds.map(\.hadHeartRate)
        }
        let read = Self.reading(at: now)
        #expect(try had(read, at: now) == [true, true])
        #expect(try had(nil, before: true, at: now) == [true, true])
        #expect(try had(nil, at: now) == [false, false])
        #expect(try had(Self.reading(at: live.heartRateStart - 1), at: now) == [false, false])
        // Stale, and the count run out with the set not yet logged.
        #expect(try had(read, at: read.stale).first == true)
        let end = try live.workoutSession.date(ofClock: #require(live.timedSet).endClock)
        #expect(try had(read, at: end + 0.5) == [true])
    }

    @Test("With nothing due, it goes stale as the reading does, which a newer reading moves on")
    func staleWithReading() {
        for fixture in [WatchFixture.set, .paused] {
            let (live, now) = fixture.live
            let read = Self.reading(at: now - 2)
            let newer = Self.reading(at: now)
            #expect(live.activityUpdate(at: now, heartRate: read)?.staleDate == read.stale)
            #expect(live.activityUpdate(at: now, heartRate: newer)?.staleDate == newer.stale)
            #expect(live.activityUpdate(at: now, heartRate: read)?.wake == read.stale)
            #expect(live.activityUpdate(at: now, heartRate: nil)?.staleDate == nil)
            #expect(live.activityUpdate(at: read.stale, heartRate: read)?.staleDate == nil)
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
            #expect(live.activityUpdate(at: now, heartRate: old)?.staleDate == change)
            #expect(live.activityUpdate(at: now, heartRate: old)?.wake == old.stale)
            // Read just before the count's end, the count is first.
            let late = change - 1
            let new = Self.reading(at: late)
            #expect(live.activityUpdate(at: late, heartRate: new)?.wake == change)
        }
    }

    @Test("A card started by a build with no heart rate still reads, and one that had it keeps it")
    func earlierBuildsCard() throws {
        let (live, now) = WatchFixture.set.live
        var state = try #require(live.activityState(
            at: now, heartRate: Self.reading(at: now), locale: Self.locale,
        ))
        state.hadHeartRate = true
        let data = try JSONEncoder().encode(state)
        #expect(try JSONDecoder().decode(WorkoutActivityState.self, from: data) == state)

        var fields = try #require(JSONSerialization.jsonObject(with: data) as? [String: Any])
        let earlier: Set = [
            "line", "figures", "bars", "place", "side", "next", "nextOnceUp", "timeStart",
            "heldTime", "count", "startInEnd", "heldStartIn", "nextCount", "whenCountEnds",
            "isPaused", "isResting", "isRestBeforeExercise", "isFinishing",
        ]
        fields = fields.filter { earlier.contains($0.key) }
        let read = try JSONDecoder().decode(
            WorkoutActivityState.self, from: JSONSerialization.data(withJSONObject: fields),
        )
        #expect(read.line == state.line)
        #expect(read.heartRate == nil)
        #expect(!read.hadHeartRate)
    }
}
