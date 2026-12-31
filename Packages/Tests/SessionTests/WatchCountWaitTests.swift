import Foundation
import Health
import Testing
@testable import Session
@testable import WorkoutRules
@testable import WorkoutStore

/// The Watch's wait for the phone to begin a set's count (`WatchWorkout.countGrace`), over a
/// `LinkWire`, on a clock the test moves by hand.
@MainActor
@Suite("The Watch's wait for the phone's count")
struct WatchCountWaitTests {
    final class Moment {
        var date = Date.now
    }

    let wire = LinkWire()
    let workout = WatchFixture.supersetWorkout
    let fixture: HealthFixture
    let health: FakeHealth
    let session: AppSession
    let watch: WatchWorkout
    let moment = Moment()

    init() throws {
        fixture = try HealthFixture()
        health = FakeHealth(.on, store: fixture.store())
        session = fixture.launched(health, workout: workout)
        let moment = moment
        watch = WatchWorkout(
            mirror: wire.watchMirror,
            saved: nil,
            write: { _ in },
            haptic: { _ in },
            now: { moment.date },
        )
        watch.listen()
    }

    /// Starts the workout on the phone and logs its first set there, a superset's first member:
    /// the next member, another exercise, is up on the wrist with its count due. That set.
    func logFirstSet() async throws -> PlannedSet {
        let start = moment.date.addingTimeInterval(-30)
        session.start(on: workout.id, at: start)
        session.landOnFirstSet(at: start)
        wire.connect()
        try #require(await eventually { watch.live?.currentSet != nil })
        let first = try #require(watch.live?.currentSet)
        session.log(first, at: moment.date)
        try #require(await eventually { watch.live?.workoutSession.sets.count == 1 })
        return try #require(watch.live?.currentSet)
    }

    /// Logs the first set, then checks the wrist leaves the next set's count to the phone until
    /// its wait is over, and then begins it, which the phone hears.
    func waitsBeforeCounting() async throws {
        let next = try await logFirstSet()
        watch.tick()
        #expect(watch.live?.workoutSession.count == nil, "begun before the wait was over")
        moment.date += WatchWorkout.countGrace
        watch.tick()
        #expect(watch.live?.workoutSession.count?.set == next)
        #expect(await eventually { session.workoutSession?.count?.set == next })
    }

    @Test("Out of the phone's reach, the Watch begins a due count at once")
    func outOfReachCountsAtOnce() async throws {
        let link = PhoneLink(session: session, mirror: wire.phoneMirror, defaults: fixture.defaults)
        let next = try await logFirstSet()
        wire.cut()
        #expect(await eventually { !watch.isPhoneInReach })
        watch.tick()
        #expect(watch.live?.workoutSession.count?.set == next)
        _ = link
    }

    @Test("The Watch waits for the phone's count again when the same workout runs again")
    func waitsAgainOnTheSameWorkout() async throws {
        let link = PhoneLink(session: session, mirror: wire.phoneMirror, defaults: fixture.defaults)
        try await waitsBeforeCounting()
        session.discard()
        #expect(await eventually { watch.linked == nil })
        moment.date += 60
        try await waitsBeforeCounting()
        _ = link
    }
}
