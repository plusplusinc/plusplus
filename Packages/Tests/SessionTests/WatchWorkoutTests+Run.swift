import Foundation
import Health
import Synchronization
import Testing
@testable import Session
@testable import WorkoutStore

/// The workout session runs as the workout's time starts, not at Start, so the system's workout
/// card and the app count the same time.
extension WatchWorkoutTests {
    /// A workout as Start's landing leaves it, its "Start in" just begun.
    private static var landed: LiveWorkout {
        WatchFixture.run(WatchFixture.benchWorkout, sets: 0, then: 0).0
    }

    /// When `live`'s time starts, from the clock it stands at as "Start in" begins.
    private static func timeStart(of live: LiveWorkout) -> Date {
        live.workoutSession.date(ofClock: 0)
    }

    /// A Watch the phone pressed Start on, at the fixture's start, its session begun.
    private func started(_ wire: Wire) async throws -> (WatchWorkout, Task<Void, Never>) {
        wire.moment.withLock { $0 = WatchFixture.start }
        let watch = wire.watch()
        let start = Task { await watch.start() }
        try #require(await eventually { wire.timer.sleepers == 1 })
        return (watch, start)
    }

    private func tick(_ watch: WatchWorkout, _ wire: Wire, at date: Date) {
        wire.moment.withLock { $0 = date }
        watch.tick()
    }

    @Test("The workout session waits through \"Start in\" and runs as the workout's time starts")
    func runsAsTimeStarts() async throws {
        let wire = Wire()
        let (watch, start) = try await started(wire)
        let zero = Self.timeStart(of: Self.landed)
        try #require(zero > WatchFixture.start + 5)
        let id = try wire.phoneSendsState(of: Self.landed)
        #expect(try await wire.handledAll(session: id))
        tick(watch, wire, at: zero - 0.5)
        #expect(watch.sessionWaits)
        #expect(watch.wake == zero)
        tick(watch, wire, at: zero)
        #expect(await eventually { wire.runs.withLock { $0 } == [zero] })
        // Once only, however often the clock wakes after.
        tick(watch, wire, at: zero + 1)
        #expect(!watch.sessionWaits)
        start.cancel()
        await start.value
    }

    @Test("The Watch is starting from Start until the phone's workout comes")
    func startingUntilWorkout() async throws {
        let wire = Wire()
        let (watch, start) = try await started(wire)
        #expect(watch.isStarting)
        #expect(watch.live == nil)
        let id = try wire.phoneSendsState(of: Self.landed)
        #expect(try await wire.handledAll(session: id))
        #expect(!watch.isStarting)
        #expect(watch.live != nil)
        start.cancel()
        await start.value
    }

    @Test("Start's first state, sent before the phone lands on the set, runs no session early")
    func waitsForLanding() async throws {
        let wire = Wire()
        let (watch, start) = try await started(wire)
        var live = Self.landed
        let landed = live.workoutSession
        live.workoutSession.startedAt = WatchFixture.start
        live.workoutSession.count = nil
        let id = try wire.phoneSendsState(of: live)
        #expect(try await wire.handledAll(session: id))
        tick(watch, wire, at: WatchFixture.start + 1)
        #expect(watch.sessionWaits)
        let state = LinkState(rev: 2, watchSeq: 0, plan: live.workout, session: landed)
        try wire.phoneSends(.state(state), session: id)
        #expect(try await wire.handledAll(session: id))
        #expect(watch.sessionWaits)
        let zero = Self.timeStart(of: Self.landed)
        tick(watch, wire, at: zero)
        #expect(await eventually { wire.runs.withLock { $0 } == [zero] })
        start.cancel()
        await start.value
    }

    @Test("A pause during \"Start in\" holds the workout session until the time's moved start")
    func pauseMovesRun() async throws {
        let wire = Wire()
        let (watch, start) = try await started(wire)
        let zero = Self.timeStart(of: Self.landed)
        let id = try wire.phoneSendsState(of: Self.landed)
        #expect(try await wire.handledAll(session: id))
        wire.moment.withLock { $0 = WatchFixture.start + 2 }
        watch.tap(.pause)
        tick(watch, wire, at: zero + 4)
        #expect(watch.sessionWaits)
        watch.tap(.resume) // Paused from 2 seconds in to 4 past the first start.
        let moved = zero + zero.timeIntervalSince(WatchFixture.start) + 2
        tick(watch, wire, at: moved - 0.5)
        #expect(watch.sessionWaits)
        tick(watch, wire, at: moved)
        #expect(await eventually { wire.runs.withLock { $0.count } == 1 })
        let ran = try #require(wire.runs.withLock { $0.first })
        #expect(abs(ran.timeIntervalSince(moved)) < 0.01)
        start.cancel()
        await start.value
    }

    @Test("A Discard during \"Start in\" never runs the workout session, and Done ends it")
    func discardNeverRuns() async throws {
        let wire = Wire()
        let (watch, start) = try await started(wire)
        let id = try wire.phoneSendsState(of: Self.landed)
        #expect(try await wire.handledAll(session: id))
        watch.tap(.discard)
        tick(watch, wire, at: Self.timeStart(of: Self.landed) + 1)
        try wire.phoneSends(.ended(LinkEnd(nil, at: .now)), session: id)
        #expect(await eventually { wire.ends.withLock { $0 } == 1 })
        #expect(wire.runs.withLock { $0.isEmpty })
        start.cancel()
        await start.value
    }

    @Test("Another app's workout during \"Start in\" leaves no session to run until Continue")
    func takenOverWhileWaiting() async throws {
        let wire = Wire()
        let (watch, start) = try await started(wire)
        let zero = Self.timeStart(of: Self.landed)
        let id = try wire.phoneSendsState(of: Self.landed)
        #expect(try await wire.handledAll(session: id))
        wire.takeOver()
        #expect(await eventually { watch.stopped == .anotherApp })
        #expect(!watch.sessionWaits)
        wire.moment.withLock { $0 = zero + 60 }
        await watch.continueHere()
        // Long into the workout, its new session counts from Continue.
        #expect(await eventually { wire.runs.withLock { $0 } == [zero + 60] })
        start.cancel()
        await start.value
    }

    @Test("Relaunched after a crash in \"Start in\", the Watch runs the session it kept")
    func recoveredRuns() async throws {
        let live = Self.landed
        var linked = LinkedWorkout()
        let state = LinkState(rev: 1, watchSeq: 0, plan: live.workout, session: live.workoutSession)
        linked.take(state, for: live.workoutSession.id)
        let wire = Wire(recovers: true)
        let zero = Self.timeStart(of: live)
        let watch = try wire.watch(saved: JSONEncoder().encode(linked), now: zero + 2)
        await watch.recover()
        #expect(await eventually { wire.runs.withLock { $0.count } == 1 })
        let ran = try #require(wire.runs.withLock { $0.first })
        #expect(abs(ran.timeIntervalSince(zero)) < 0.01)
    }
}
