import Foundation
import Synchronization
import Testing
@testable import Health
@testable import Session
@testable import WorkoutStore

/// A workout started with the Watch out of reach, on a phone app never closed: the phone asks
/// the queued way as the Start fails, and again as the app comes to the front.
extension LinkBothEndsTests {
    /// Start on the phone with the Watch out of reach, so the Watch app doesn't open.
    private func startOutOfReach() async throws -> PhoneLink {
        await session.refreshLog()
        wire.opensFail.withLock { $0 = true }
        let link = launchLink()
        let start = Date.now.addingTimeInterval(-30)
        session.start(on: workout.id, at: start)
        session.landOnFirstSet(at: start)
        try #require(await eventually { opens == 1 })
        return link
    }

    private var hellos: Int {
        wire.waitingForWatch.count { $0.body == .hello }
    }

    /// The Watch answers what the phone asks, and the phone opens the Watch app for it.
    private func answered(opening count: Int) async throws {
        wire.deliverToWatch()
        try #require(await eventually { !wire.waitingForPhone.isEmpty })
        wire.deliverToPhone()
        try #require(await eventually { opens == count })
    }

    @Test("A Start the Watch was out of reach for comes up once it is back, the phone untouched")
    func failedStartAsks() async throws {
        let link = try await startOutOfReach()
        try #require(await eventually { hellos == 1 })
        // Back and forth to the front while it waits, the question already waits with the system.
        link.comeForward()
        link.comeForward()
        #expect(hellos == 1)
        wire.opensFail.withLock { $0 = false }
        try await answered(opening: 2)
        try await watchStarts()
        #expect(await eventually { agree() })
        #expect(begins == 1)
    }

    @Test("An open that fails for an answer asks again only as the app comes to the front")
    func failedOpenAsksAgain() async throws {
        let link = try await startOutOfReach()
        try #require(await eventually { hellos == 1 })
        try await answered(opening: 2)
        try #require(await eventually { link.bringUp.openedAt == nil })
        #expect(hellos == 0, "It would loop")

        link.comeForward()
        #expect(hellos == 1)
        wire.opensFail.withLock { $0 = false }
        try await answered(opening: 3)
        try await watchStarts()
        #expect(await eventually { agree() })
    }

    @Test("An open that may still bring the Watch up is asked about only once it has had time")
    func openGivenTime() async throws {
        await session.refreshLog()
        var date = Date.now
        let link = launchLink { date }
        session.start(on: workout.id, at: date)
        session.landOnFirstSet(at: date)
        try #require(await eventually { opens == 1 })
        link.comeForward()
        #expect(hellos == 0)
        date += PhoneLink.openWait
        link.comeForward()
        #expect(hellos == 1)
    }

    @Test("A Watch that connected for the workout is never asked about it, in reach or not")
    func connectedNotAsked() async throws {
        await session.refreshLog()
        var date = Date.now
        let link = launchLink { date }
        session.start(on: workout.id, at: date)
        session.landOnFirstSet(at: date)
        try await watchStarts()
        try #require(await eventually { agree() })
        date += PhoneLink.openWait
        wire.cut()
        try #require(await eventually { !link.isConnected })
        link.comeForward()
        #expect(hellos == 0)
        // The next workout, started out of reach, is asked about.
        wire.opensFail.withLock { $0 = true }
        session.discard()
        session.start(on: workout.id, at: date)
        #expect(await eventually { hellos == 1 })
        #expect(opens == 2)
    }

    @Test("A workout over on the phone is asked about no more, and a late answer opens nothing")
    func finishedNotAsked() async throws {
        let link = try await startOutOfReach()
        try #require(await eventually { hellos == 1 })
        session.finish(at: .now)
        await session.writesLanded()
        link.comeForward()
        #expect(hellos == 1)
        // Its question, answered now, opens nothing.
        wire.deliverToWatch()
        try #require(await eventually { !wire.waitingForPhone.isEmpty })
        session.start(on: workout.id, at: .now)
        try #require(await eventually { opens == 2 })
        try await phoneTakesQueued()
        #expect(opens == 2)
    }

    @Test("A background wake lasts until the Watch's answer has gone to the system")
    func wakeOutlastsAnswer() async throws {
        let wake = Mutex(QueueWake())
        let (received, feed) = AsyncStream.makeStream(of: Data.self)
        let woken = WatchWorkout(
            mirror: .unavailable,
            saved: nil,
            write: { _ in },
            haptic: { _ in },
            // As the live queue: a send is transferred a moment later, here when the test says.
            queue: WatchQueue(
                received: received,
                send: { _ in wake.withLock { $0.transfersAsked += 1 } },
                handled: { wake.withLock { $0.handled += 1 } },
            ),
            defaults: fixture.defaults,
        )
        woken.listen()
        wake.withLock { $0.delivered += 1 }
        try feed.yield(LinkMessage(session: UUID(), body: .hello, ask: UUID()).encoded())
        try #require(await eventually { wake.withLock { $0.handled } == 1 })
        #expect(wake.withLock { $0.transfersAsked } == 1)
        #expect(!wake.withLock { $0.isSettled })
        wake.withLock { $0.transfersRun += 1 }
        #expect(wake.withLock { $0.isSettled })
    }
}
