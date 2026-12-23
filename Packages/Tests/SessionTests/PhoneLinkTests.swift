import Foundation
import Health
import Synchronization
import Testing
@testable import Session
@testable import WorkoutStore

/// The phone's side of the link, against a fake mirrored session: what it sends the Watch, and
/// what it does with the Watch's actions.
@MainActor
@Suite("Phone link")
struct PhoneLinkTests {
    /// What the fake was asked, and a way to play the Watch's side.
    final class FakeMirror: Sendable {
        let sent = Mutex<[LinkMessage]>([])
        let opened = Mutex(0)
        let events: AsyncStream<MirrorEvent>
        let watch: AsyncStream<MirrorEvent>.Continuation

        init() {
            (events, watch) = AsyncStream.makeStream(of: MirrorEvent.self)
        }

        var mirror: WorkoutMirror {
            WorkoutMirror(
                events: events,
                openWatchApp: { self.opened.withLock { $0 += 1 } },
                send: { data in
                    if let message = LinkMessage.decoded(from: data) {
                        self.sent.withLock { $0.append(message) }
                    }
                },
            )
        }

        func states() -> [LinkState] {
            sent.withLock { $0 }.compactMap {
                if case let .state(state) = $0.body {
                    state
                } else {
                    nil
                }
            }
        }

        func ends() -> [LinkEnd] {
            sent.withLock { $0 }.compactMap {
                if case let .ended(end) = $0.body {
                    end
                } else {
                    nil
                }
            }
        }
    }

    /// Each test's own, as the link keeps what it applied there.
    private let defaults = UserDefaults(suiteName: "PhoneLinkTests.\(UUID())")!

    @Test("Start brings up the Watch app once; a handed-over session hears hello, then the workout")
    func startAndConnect() async throws {
        let workout = WatchFixture.benchWorkout
        let session = AppSession(workout: workout, store: nil, namer: .muscleGroupsOnly)
        let fake = FakeMirror()
        let link = PhoneLink(session: session, mirror: fake.mirror, defaults: defaults)
        session.start(on: workout.id, at: .now)
        #expect(await eventually { fake.opened.withLock { $0 } == 1 })

        fake.watch.yield(.connected)
        #expect(await eventually { fake.sent.withLock { $0 }.contains { $0.body == .hello } })
        let id = try #require(session.workoutSession?.id)
        let hello = try LinkMessage(session: id, body: .hello).encoded()
        fake.watch.yield(.received(hello))
        #expect(await eventually { fake.states().last?.plan != nil })
        #expect(fake.opened.withLock { $0 } == 1)
        _ = link
    }

    @Test("The Watch's actions are applied once each, however often they come")
    func actionsOnce() async throws {
        let workout = WatchFixture.benchWorkout
        let session = AppSession(workout: workout, store: nil, namer: .muscleGroupsOnly)
        let fake = FakeMirror()
        let link = PhoneLink(session: session, mirror: fake.mirror, defaults: defaults)
        let start = Date.now.addingTimeInterval(-30)
        session.start(on: workout.id, at: start)
        session.landOnFirstSet(at: start)
        fake.watch.yield(.connected)
        let running = try #require(session.workoutSession)
        let set = try #require(LiveWorkout(workout: workout, workoutSession: running).currentSet)
        let now = Date.now
        let actions = LinkMessage(session: running.id, body: .actions([
            LinkAction(seq: 1, at: now, action: .log(set)),
            LinkAction(seq: 2, at: now, action: .extendRest(by: 15)),
            LinkAction(seq: 3, at: now.addingTimeInterval(1), action: .skipRest),
            LinkAction(seq: 4, at: now.addingTimeInterval(2), action: .pause),
            LinkAction(seq: 5, at: now.addingTimeInterval(3), action: .resume),
        ]))
        let data = try actions.encoded()
        fake.watch.yield(.received(data))
        fake.watch.yield(.received(data))
        #expect(await eventually { fake.states().last?.watchSeq == 5 })
        let logged = try #require(session.workoutSession)
        #expect(logged.sets.count == 1)
        #expect(logged.sets.first?.restAdjustment == 15)
        #expect(logged.sets.first?.restSkippedAt != nil)
        #expect(logged.pauses.count == 1)
        _ = link
    }

    @Test("Coming to the front asks the Watch again for what it holds")
    func helloOnComingForward() async throws {
        let workout = WatchFixture.benchWorkout
        let session = AppSession(workout: workout, store: nil, namer: .muscleGroupsOnly)
        let fake = FakeMirror()
        let link = PhoneLink(session: session, mirror: fake.mirror, defaults: defaults)
        session.start(on: workout.id, at: .now)
        fake.watch.yield(.connected)
        let id = try #require(session.workoutSession?.id)
        try fake.watch.yield(.received(LinkMessage(session: id, body: .hello).encoded()))
        #expect(await eventually { !fake.states().isEmpty })
        let answered = fake.sent.withLock { $0.count }

        link.comeForward()
        #expect(await eventually {
            fake.sent.withLock { $0.dropFirst(answered) }.contains { $0.body == .hello }
        })
        _ = link
    }

    /// Real time, as what is tested is the hello's once-a-second round: a window longer than
    /// one round, after the disconnect has landed, holds no hello.
    @Test("A disconnect stops the hellos, and the next hand-over starts them again")
    func disconnectStopsHello() async throws {
        let workout = WatchFixture.benchWorkout
        let session = AppSession(workout: workout, store: nil, namer: .muscleGroupsOnly)
        let fake = FakeMirror()
        let link = PhoneLink(session: session, mirror: fake.mirror, defaults: defaults)
        session.start(on: workout.id, at: .now)
        fake.watch.yield(.connected)
        let hellos = { fake.sent.withLock { $0 }.count { $0.body == .hello } }
        #expect(await eventually { hellos() > 0 })

        fake.watch.yield(.disconnected)
        try await Task.sleep(for: .milliseconds(1200))
        let atDisconnect = hellos()
        try await Task.sleep(for: .milliseconds(1200))
        #expect(hellos() == atDisconnect, "The Watch is out of reach, and asked on")

        fake.watch.yield(.connected)
        #expect(await eventually { hellos() > atDisconnect })
        _ = link
    }

    @Test("Finish on the phone tells the Watch it finished, before the log holds it")
    func finishOnPhone() async throws {
        let workout = WatchFixture.benchWorkout
        let session = AppSession(workout: workout, store: nil, namer: .muscleGroupsOnly)
        let fake = FakeMirror()
        let link = PhoneLink(session: session, mirror: fake.mirror, defaults: defaults)
        let start = Date.now.addingTimeInterval(-30)
        session.start(on: workout.id, at: start)
        session.landOnFirstSet(at: start)
        fake.watch.yield(.connected)
        #expect(await eventually { fake.sent.withLock { $0 }.contains { $0.body == .hello } })
        let running = try #require(session.workoutSession)
        let set = try #require(LiveWorkout(workout: workout, workoutSession: running).currentSet)
        session.receive(.log(set), at: .now)
        #expect(session.workoutSession?.sets.count == 1)
        #expect(session.log == nil)
        session.finish()
        #expect(await eventually { fake.ends().first?.finished == true })
        #expect(fake.ends().first?.sets == 1)
        _ = link
    }

    /// `comeForward()` queues a hello round on the main actor ahead of the finish's end, the
    /// order a busy main actor gave Xcode Cloud's run 811: the round must send nothing.
    @Test("A hello due as the phone finishes sends no end for another workout")
    func helloAtFinish() async throws {
        let workout = WatchFixture.benchWorkout
        let session = AppSession(workout: workout, store: nil, namer: .muscleGroupsOnly)
        let fake = FakeMirror()
        let link = PhoneLink(session: session, mirror: fake.mirror, defaults: defaults)
        let start = Date.now.addingTimeInterval(-30)
        session.start(on: workout.id, at: start)
        session.landOnFirstSet(at: start)
        fake.watch.yield(.connected)
        #expect(await eventually { fake.sent.withLock { $0 }.contains { $0.body == .hello } })
        let running = try #require(session.workoutSession)
        link.comeForward()
        session.finish()
        #expect(await eventually { !fake.ends().isEmpty })
        #expect(fake.sent.withLock { $0 }.allSatisfy { $0.session == running.id })
        _ = link
    }

    @Test("A relaunched phone applies no Watch action twice, and its states still count")
    func relaunch() async throws {
        let workout = WatchFixture.benchWorkout
        let session = AppSession(workout: workout, store: nil, namer: .muscleGroupsOnly)
        let fake = FakeMirror()
        var link: PhoneLink? = PhoneLink(session: session, mirror: fake.mirror, defaults: defaults)
        let start = Date.now.addingTimeInterval(-30)
        session.start(on: workout.id, at: start)
        session.landOnFirstSet(at: start)
        fake.watch.yield(.connected)
        let running = try #require(session.workoutSession)
        let set = try #require(LiveWorkout(workout: workout, workoutSession: running).currentSet)
        let rest = try LinkMessage(session: running.id, body: .actions([
            LinkAction(seq: 1, at: .now, action: .log(set)),
        ])).encoded()
        fake.watch.yield(.received(rest))
        #expect(await eventually { fake.states().last?.watchSeq == 1 })
        let before = try #require(fake.states().last?.rev)
        let once = session.workoutSession
        #expect(once?.sets.count == 1)

        link = nil
        let relaunched = FakeMirror()
        let again = PhoneLink(session: session, mirror: relaunched.mirror, defaults: defaults)
        relaunched.watch.yield(.connected)
        relaunched.watch.yield(.received(rest))
        #expect(await eventually { relaunched.states().last?.watchSeq == 1 })
        #expect(session.workoutSession == once)
        #expect(try #require(relaunched.states().last?.rev) > before)
        _ = (link, again)
    }

    @Test("The next workout applies the Watch's actions from its first, numbered from 1 again")
    func nextWorkoutCountsAfresh() async throws {
        let workout = WatchFixture.benchWorkout
        let session = AppSession(workout: workout, store: nil, namer: .muscleGroupsOnly)
        let fake = FakeMirror()
        let link = PhoneLink(session: session, mirror: fake.mirror, defaults: defaults)
        fake.watch.yield(.connected)
        for _ in 1 ... 2 {
            let start = Date.now.addingTimeInterval(-30)
            session.start(on: workout.id, at: start)
            session.landOnFirstSet(at: start)
            let running = try #require(session.workoutSession)
            let live = LiveWorkout(workout: workout, workoutSession: running)
            let log = try LinkAction(seq: 1, at: .now, action: .log(#require(live.currentSet)))
            try fake.watch.yield(.received(
                LinkMessage(session: running.id, body: .actions([log])).encoded(),
            ))
            #expect(await eventually { session.workoutSession?.sets.count == 1 })
            session.finish()
        }
        _ = link
    }

    @Test("An old workout screen going leaves the new one playing the Watch's actions")
    func outsidePlayerOwner() {
        let session = AppSession(
            workout: WatchFixture.benchWorkout,
            store: nil,
            namer: .muscleGroupsOnly,
        )
        let (old, new) = (UUID(), UUID())
        var played: [UUID] = []
        session.attach(ShownScreen(id: old) { _, _ in played.append(old) })
        session.attach(ShownScreen(id: new) { _, _ in played.append(new) })
        session.detachScreen(old)
        session.receive(.skipRest, at: .now)
        #expect(played == [new])
        session.detachScreen(new)
        session.receive(.skipRest, at: .now)
        #expect(played == [new])
    }

    @Test("A message for a workout the phone is not running is answered with its end")
    func unknownSession() async throws {
        let session = AppSession(
            workout: WatchFixture.benchWorkout,
            store: nil,
            namer: .muscleGroupsOnly,
        )
        let fake = FakeMirror()
        let link = PhoneLink(session: session, mirror: fake.mirror, defaults: defaults)
        let stray = UUID()
        try fake.watch.yield(.received(LinkMessage(session: stray, body: .hello).encoded()))
        #expect(await eventually {
            fake.sent.withLock { $0 }.contains {
                if case .ended = $0.body {
                    $0.session == stray
                } else {
                    false
                }
            }
        })
        _ = link
    }
}
