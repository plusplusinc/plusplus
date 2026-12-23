import Foundation
import Testing
@testable import Session
@testable import WorkoutStore

/// The phone's answer about a workout it is not running, which needs the log: until the log is
/// read it says nothing, and the Watch's resend gets the true answer once it is.
extension PhoneLinkTests {
    /// A store holding one finished workout session, and that session.
    private static func storeWithFinish() async throws -> (Store, WorkoutSession.ID) {
        let store = try Store(modelContainer: WorkoutStoreContainer.make(
            mode: .inMemory,
            schema: Store.schema,
        ))
        let start = Date(timeIntervalSinceReferenceDate: 820_000_000)
        let finished = WorkoutSession(
            workoutID: UUID(),
            workoutName: "Upper",
            startedAt: start,
            endedAt: start.addingTimeInterval(3000),
        )
        try await store.save(finished)
        return (store, finished.id)
    }

    /// The link on a session over a store, and the fake playing the Watch.
    private struct Linked {
        let session: AppSession
        let link: PhoneLink
        let fake: FakeMirror

        init(over store: Store) {
            session = AppSession(workout: Workout(), store: store, namer: .muscleGroupsOnly)
            fake = FakeMirror()
            let defaults = UserDefaults(suiteName: "PhoneLinkTests.\(UUID())")!
            link = PhoneLink(session: session, mirror: fake.mirror, defaults: defaults)
        }
    }

    private static func ends(for id: UUID, in fake: FakeMirror) -> [LinkEnd] {
        fake.sent.withLock { $0 }.compactMap {
            if case let .ended(end) = $0.body, $0.session == id {
                end
            } else {
                nil
            }
        }
    }

    @Test("Asked about a finished workout before the log is read, the phone waits for the log")
    func askedBeforeLog() async throws {
        let (store, id) = try await Self.storeWithFinish()
        let linked = Linked(over: store)
        let (session, fake) = (linked.session, linked.fake)
        try fake.watch.yield(.received(LinkMessage(session: id, body: .hello).encoded()))
        // A connect with nothing running says hello as an end under a new id, after the message
        // above is handled: once that is out, any answer about `id` would be too.
        fake.watch.yield(.connected)
        #expect(await eventually { !fake.ends().isEmpty })
        #expect(Self.ends(for: id, in: fake).isEmpty, "answered before the log was read")
        await session.refreshLog()
        try fake.watch.yield(.received(LinkMessage(session: id, body: .hello).encoded()))
        #expect(await eventually { Self.ends(for: id, in: fake).first?.finished == true })
        _ = linked.link
    }

    @Test("Asked before the log is read, the phone answers once it is, three times, link up or not")
    func answeredAfterLogThrice() async throws {
        let (store, id) = try await Self.storeWithFinish()
        let linked = Linked(over: store)
        let (session, fake) = (linked.session, linked.fake)
        fake.watch.yield(.connected)
        #expect(await eventually { !fake.ends().isEmpty })
        try fake.watch.yield(.received(LinkMessage(session: id, body: .hello).encoded()))
        #expect(await eventually { linked.link.askedBeforeLog.contains(id) })
        // Heard as down meanwhile, as the flag can trail a link the system brings back itself.
        fake.watch.yield(.disconnected)
        #expect(await eventually { !linked.link.isConnected })
        await session.refreshLog()
        #expect(await eventually { Self.ends(for: id, in: fake).count == 3 })
        #expect(Self.ends(for: id, in: fake).allSatisfy { $0.finished })
        _ = linked.link
    }

    @Test("Once the log is read, a workout not in it is answered as discarded")
    func notInLog() async throws {
        let (store, _) = try await Self.storeWithFinish()
        let linked = Linked(over: store)
        let (session, fake) = (linked.session, linked.fake)
        await session.refreshLog()
        let stray = UUID()
        try fake.watch.yield(.received(LinkMessage(session: stray, body: .hello).encoded()))
        #expect(await eventually { !Self.ends(for: stray, in: fake).isEmpty })
        #expect(Self.ends(for: stray, in: fake).first?.finished == false)
        _ = linked.link
    }

    @Test("A Watch's question about another workout is answered three times; its held taps once")
    func answersAboutAnother() async throws {
        let (store, _) = try await Self.storeWithFinish()
        let linked = Linked(over: store)
        let (session, fake) = (linked.session, linked.fake)
        await session.refreshLog()
        let (asked, tapped) = (UUID(), UUID())
        // Held taps are sent again every few seconds, which asks again; a hello is not.
        try fake.watch.yield(.received(LinkMessage(session: tapped, body: .actions([])).encoded()))
        try fake.watch.yield(.received(LinkMessage(session: asked, body: .hello).encoded()))
        #expect(await eventually { Self.ends(for: asked, in: fake).count == 3 })
        #expect(Self.ends(for: tapped, in: fake).count == 1)
        _ = linked.link
    }
}
