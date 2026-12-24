import Foundation
import Health
import Synchronization
import Testing
@testable import Session
@testable import WorkoutStore

/// The phone's app quit and opened again with a workout the Watch never took, as one out of
/// reach at Start: the Watch says so to the launch's queued hello, and the phone opens the Watch
/// app for it, once. A Watch that has it, or let it go, is never opened again for it.
extension LinkBothEndsTests {
    /// Start on the phone with the Watch out of reach, so the Watch app never came up, then the
    /// phone's app quit and opened again.
    private func relaunchedNeverTaken() async throws -> PhoneLink {
        await session.refreshLog()
        var link = launchLink()
        let start = Date.now.addingTimeInterval(-30)
        session.start(on: workout.id, at: start)
        session.landOnFirstSet(at: start)
        try #require(await eventually { opens == 1 })
        wire.quitPhone()
        link = launchLink()
        return link
    }

    private var opens: Int {
        wire.watchAppOpens.withLock { $0 }
    }

    private var begins: Int {
        wire.sessionBegins.withLock { $0 }
    }

    /// The system brings the Watch app up for the phone's Start, and the link with it.
    private func watchStarts() async throws {
        let before = begins
        Task { await watch.start() }
        try #require(await eventually { begins == before + 1 && watch.hasSession })
        wire.connect()
    }

    /// The Watch takes what the phone queued: once it answers a hello for a workout it
    /// never had, queued last, it has handled the rest. What else it queued back.
    private func watchAnswers() async throws -> [LinkMessage] {
        let last = UUID()
        try wire.queueToWatch(LinkMessage(session: last, body: .hello, ask: last))
        wire.deliverToWatch()
        try #require(await eventually { wire.waitingForPhone.last?.session == last })
        return wire.waitingForPhone.dropLast()
    }

    /// The phone takes what the Watch queued: once it applies a set, queued last, it has handled
    /// the rest.
    private func phoneTakesQueued() async throws {
        session.skipRest(at: .now)
        let running = try #require(session.workoutSession)
        let live = LiveWorkout(workout: session.current, workoutSession: running)
        let set = try #require(live.currentSet)
        let seq = PhoneLink.applied(in: running.id, fixture.defaults) + 1
        try wire.queueToPhone(LinkMessage(session: running.id, body: .actions([
            LinkAction(seq: seq, at: .now, action: .log(set)),
        ])))
        wire.deliverToPhone()
        // Kept as applied, too: the next one is numbered from it.
        try #require(await eventually { PhoneLink.applied(in: running.id, fixture.defaults) == seq
        })
        #expect(session.workoutSession?.sets.count == running.sets.count + 1)
    }

    @Test(
        "A phone relaunched with a workout the Watch never took opens the Watch app for it, once",
        arguments: [0, 2],
    )
    func neverTakenOpens(logged: Int) async throws {
        let link = try await relaunchedNeverTaken()
        for _ in 0 ..< logged {
            try logOnPhone()
            session.skipRest(at: .now)
        }
        #expect(opens == 1, "Not before the Watch answers")
        wire.deliverToWatch()
        try #require(await eventually { !wire.waitingForPhone.isEmpty })
        let answer = try #require(wire.waitingForPhone.first)
        wire.deliverToPhone()
        try #require(await eventually { opens == 2 })

        try await watchStarts()
        try #require(await eventually { agree() })
        #expect(watch.live?.workoutSession.sets.count == logged)
        // The answer again, and a change on the phone, open it no more.
        try wire.queueToPhone(answer)
        try await phoneTakesQueued()
        session.togglePause(at: .now)
        #expect(await eventually { watch.live?.workoutSession.isPaused == true })
        #expect(opens == 2)
        #expect(begins == 1)
        _ = link
    }

    @Test("An answer the Watch app doesn't come up for opens it once, until the next launch asks")
    func answerOpensOnce() async throws {
        var link = try await relaunchedNeverTaken()
        wire.deliverToWatch()
        try #require(await eventually { !wire.waitingForPhone.isEmpty })
        let answer = try #require(wire.waitingForPhone.first)
        wire.deliverToPhone()
        try #require(await eventually { opens == 2 })
        try wire.queueToPhone(answer)
        try await phoneTakesQueued()
        #expect(opens == 2)

        // The next launch takes no answer but its own.
        wire.quitPhone()
        link = launchLink()
        try wire.queueToPhone(answer)
        try await phoneTakesQueued()
        #expect(opens == 2)
        wire.deliverToWatch()
        try #require(await eventually { !wire.waitingForPhone.isEmpty })
        wire.deliverToPhone()
        #expect(await eventually { opens == 3 })
        _ = link
    }

    @Test("An answer that comes once the Watch has the workout starts nothing again")
    func answerAfterTaken() async throws {
        let link = try await relaunchedNeverTaken()
        wire.deliverToWatch()
        try #require(await eventually { !wire.waitingForPhone.isEmpty })
        // The Start before the relaunch reaches the Watch after its answer, but ahead of it.
        try await watchStarts()
        try #require(await eventually { agree() })
        wire.cut()
        try #require(await eventually { !link.isConnected })
        try await phoneTakesQueued()
        #expect(opens == 1)
        #expect(begins == 1)
    }

    @Test("An answer about a workout over on the phone opens nothing, and ends nothing")
    func answerAfterFinish() async throws {
        let link = try await relaunchedNeverTaken()
        let id = try #require(session.workoutSession?.id)
        wire.deliverToWatch()
        try #require(await eventually { !wire.waitingForPhone.isEmpty })
        session.finish(at: .now)
        #expect(await endQueued(for: id))
        session.start(on: workout.id, at: .now)
        try #require(await eventually { opens == 2 }) // The next workout's own.
        // An end sent for the old one would end the Start the Watch waits in for this one.
        let ends = wire.fromPhone.withLock { $0.count { $0.session == id } }
        try await phoneTakesQueued()
        #expect(opens == 2)
        #expect(wire.fromPhone.withLock { $0.count { $0.session == id } } == ends)
        _ = link
    }

    @Test("A phone relaunched while the Watch waits on its Start is handed that session")
    func relaunchDuringStart() async throws {
        let link = try await relaunchedNeverTaken()
        Task { await watch.start() }
        try #require(await eventually { watch.hasSession && begins == 1 })
        // Its session went to the launch before.
        wire.deliverToWatch()
        #expect(await eventually { agree() })
        #expect(wire.mirrorsAgain.withLock { $0 } == 1)
        #expect(wire.waitingForPhone.isEmpty)
        #expect(opens == 1)
        #expect(begins == 1)
        _ = link
    }

    enum LetGo: CaseIterable {
        case finish
        case discard
        case leave
    }

    /// The phone still runs it, as when its app was killed before the end was stored, or as
    /// Leave tells the phone nothing.
    @Test(
        "A Watch where the workout was finished, discarded, or left doesn't get it back",
        arguments: LetGo.allCases,
    )
    func letGoStaysGone(how: LetGo) async throws {
        await session.refreshLog()
        var link = try await start()
        #expect(await eventually { agree() })
        let running = try #require(session.workoutSession)
        if how == .leave {
            wire.stopSession()
            #expect(await eventually { watch.stopped != nil })
            watch.leaveStopped()
        } else {
            wire.cut()
            watch.tap(how == .finish ? .finish : .discard)
            let seq = watch.linked?.pending.last?.seq
            let end = how == .finish ? running.finishing(at: .now) : nil
            try wire.toWatch(LinkMessage(
                session: running.id,
                body: .ended(LinkEnd(end, at: .now, watchSeq: seq)),
            ))
        }
        try #require(await eventually { watch.linked == nil })
        wire.quitPhone()
        link = launchLink()
        #expect(try await watchAnswers().isEmpty)

        // The Watch app relaunched since, too.
        let answered = Mutex<[Data]>([])
        let relaunched = WatchWorkout(
            mirror: .unavailable,
            saved: nil,
            write: { _ in },
            haptic: { _ in },
            queue: WatchQueue(
                received: AsyncStream { $0.finish() },
                send: { data in answered.withLock { $0.append(data) } },
            ),
            defaults: fixture.defaults,
        )
        relaunched.phoneLaunched(asking: running.id, ask: UUID())
        #expect(answered.withLock { $0 }.isEmpty)
        _ = link
    }
}
