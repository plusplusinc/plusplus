import Foundation
import Testing
@testable import Session
@testable import WorkoutRules
@testable import WorkoutStore

/// The Watch's heart rate on its way to the phone. What either then shows of a reading, and for
/// how long, is `HeartRateTests`'.
extension WatchWorkoutTests {
    @Test("A heart rate goes to the phone as its number changes, and again before it goes stale")
    func sendsHeartRateAsItChanges() async throws {
        let wire = Wire()
        let watch = wire.watch()
        let (live, at) = WatchFixture.set.live
        let id = try wire.phoneSendsState(of: live)
        let resend = WatchWorkout.heartRateResend
        let first = HeartRate(beatsPerMinute: 124, at: at)
        let same = HeartRate(beatsPerMinute: 124.4, at: at + 5)
        let changed = HeartRate(beatsPerMinute: 125, at: at + 10)
        let steady = HeartRate(beatsPerMinute: 125, at: at + 10 + resend - 1)
        let ageing = HeartRate(beatsPerMinute: 125, at: at + 10 + resend)
        for reading in [first, same, changed, steady, ageing] {
            wire.beat(reading)
        }
        #expect(await eventually {
            [first, changed, ageing].allSatisfy {
                wire.sent(.heartRate(WireHeartRate($0)), session: id) == 1
            }
        })
        #expect(try await wire.handledAll(session: id))
        for reading in [same, steady] {
            #expect(wire.sent(.heartRate(WireHeartRate(reading)), session: id) == 0)
        }
        #expect(watch.heartRate == ageing)
        // The phone could never drop one it holds while the Watch still reads the same number.
        #expect(resend < HeartRate.shownFor)
    }
}

extension LinkBothEndsTests {
    @Test("The Watch's heart rate reaches the phone, and a phone app launched since")
    func heartRateReachesPhone() async throws {
        let link = try await start()
        let reading = HeartRate(beatsPerMinute: 124, at: .now)
        wire.beat(reading)
        #expect(await eventually { session.heartRate == reading })

        // As in a new launch's session, which has none until the Watch says it again.
        session.heartRate = nil
        wire.connect()
        let next = HeartRate(beatsPerMinute: 124, at: reading.at + 1)
        wire.beat(next)
        #expect(await eventually { session.heartRate == next })
        _ = link
    }
}

extension PhoneLinkTests {
    @Test("A ride goes to the Watch in the zones read as it connects, and again once they change")
    func zonesReachWatch() async throws {
        let health = FakeHealth(.on)
        health.heartRateZones.withLock { $0 = [
            HeartRateRange(low: nil, high: 113),
            HeartRateRange(low: 114, high: 132),
        ] }
        let bike = try #require(Exercise.builtIn(id: "stationary-bike-ride"))
        let ride = WorkoutExercise(exercise: bike, weightUnit: .pounds)
        let workout = Workout(exercises: [ride])
        let session = AppSession(
            workout: workout,
            store: nil,
            namer: .muscleGroupsOnly,
            health: HealthSaving(client: health.client, defaults: defaults),
        )
        let fake = FakeMirror()
        let link = PhoneLink(session: session, mirror: fake.mirror, defaults: defaults)
        session.start(on: workout.id, at: .now)
        fake.watch.yield(.connected)
        let sent = { fake.states().compactMap(\.plan).last?.workout.exercises[0].plan }
        #expect(await eventually {
            sent()?.heartRateTarget == .range(HeartRateRange(low: 114, high: 132))
        })

        health.heartRateZones.withLock { $0?[1] = HeartRateRange(low: 118, high: 136) }
        await session.health.refreshHeartRateZones()
        #expect(await eventually {
            sent()?.heartRateTarget == .range(HeartRateRange(low: 118, high: 136))
        })

        // The link back, with the phone locked so that a read would fail, loses none.
        health.heartRateZones.withLock { $0 = nil }
        let plans = fake.states().count { $0.plan != nil }
        fake.watch.yield(.connected)
        let id = try #require(session.workoutSession?.id)
        try fake.watch.yield(.received(LinkMessage(session: id, body: .hello).encoded()))
        #expect(await eventually { fake.states().count { $0.plan != nil } > plans })
        #expect(session.health.heartRateZones.count == 2)

        // Read again in the app, a read that fails leaves none, on the Watch too.
        await session.health.refreshHeartRateZones()
        #expect(session.health.heartRateZones.isEmpty)
        #expect(await eventually { sent().map { $0.heartRateTarget == nil } == true })
        _ = link
    }

    @Test("A stray or overtaken heart rate is dropped, and none answers the phone's hello")
    func strayHeartRate() async throws {
        let workout = WatchFixture.benchWorkout
        let session = AppSession(workout: workout, store: nil, namer: .muscleGroupsOnly)
        let fake = FakeMirror()
        let link = PhoneLink(session: session, mirror: fake.mirror, defaults: defaults)
        session.start(on: workout.id, at: .now)
        let id = try #require(session.workoutSession?.id)
        fake.watch.yield(.connected)
        let own = HeartRate(beatsPerMinute: 124, at: .now)
        let overtaken = HeartRate(beatsPerMinute: 131, at: own.at - 5)
        let stray = HeartRate(beatsPerMinute: 99, at: own.at + 1)
        for (session, reading) in [(id, own), (id, overtaken), (UUID(), stray)] {
            try fake.watch.yield(.received(
                LinkMessage(session: session, body: .heartRate(WireHeartRate(reading))).encoded(),
            ))
        }
        // The second hello, a second on, comes only while the Watch has yet to answer.
        #expect(await eventually {
            fake.sent.withLock { $0 }.count { $0.body == .hello } >= 2
        })
        #expect(session.heartRate == own)
        #expect(fake.ends().isEmpty)
        _ = link
    }
}
