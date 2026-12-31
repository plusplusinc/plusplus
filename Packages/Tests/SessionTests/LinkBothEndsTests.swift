import Foundation
import Health
import Synchronization
import Testing
@testable import Session
@testable import WorkoutRules
@testable import WorkoutStore

/// A phone and a Watch running one workout over a `LinkWire`: what each holds after the other
/// acts, through the link dropping, the phone asleep, and the phone app relaunched. How a
/// workout ends and pauses on both is in `LinkBothEndsTests+Ends.swift`.
@MainActor
@Suite("Phone and Watch, joined")
struct LinkBothEndsTests {
    let wire = LinkWire()
    let workout = WatchFixture.benchWorkout
    let fixture: HealthFixture
    let health: FakeHealth
    let session: AppSession
    let watch: WatchWorkout
    /// What the Watch's resends of held actions wait on: still until a test moves it.
    let timer = StepClock()
    /// The same for the phone's hellos and resends, so each arrives the first time or not until
    /// a test says.
    let phoneTimer = StepClock()

    init() throws {
        fixture = try HealthFixture()
        health = FakeHealth(.on, store: fixture.store())
        session = fixture.launched(health, workout: workout)
        watch = WatchWorkout(
            mirror: wire.watchMirror,
            saved: nil,
            write: { _ in },
            haptic: { _ in },
            timer: timer,
            queue: wire.watchQueued,
            defaults: fixture.defaults,
        )
        watch.listen()
    }

    /// The phone's link as a launch makes it, over the wire as it stands and this test's own
    /// defaults, which a relaunch reads again.
    func launchLink(now: @escaping () -> Date = { .now }) -> PhoneLink {
        PhoneLink(
            session: session,
            mirror: wire.phoneMirror,
            queue: wire.phoneQueued,
            defaults: fixture.defaults,
            now: now,
            timer: phoneTimer,
        )
    }

    /// Start on the phone, half a minute ago, and the link up: the Watch on the first set.
    func start() async throws -> PhoneLink {
        let link = launchLink()
        let start = Date.now.addingTimeInterval(-30)
        session.start(on: workout.id, at: start)
        session.landOnFirstSet(at: start)
        wire.connect()
        try #require(await eventually { watch.live?.currentSet != nil })
        return link
    }

    /// Whether the two hold the same workout session, with nothing of the wrist's unconfirmed.
    func agree() -> Bool {
        guard let phone = session.workoutSession, let wrist = watch.live?.workoutSession
        else { return false }
        return phone == wrist && watch.linked?.pending.isEmpty == true
    }

    /// Logs the phone's current set on the phone.
    func logOnPhone() throws {
        let running = try #require(session.workoutSession)
        let live = LiveWorkout(workout: session.current, workoutSession: running)
        let set = try #require(live.currentSet)
        session.log(set, at: .now)
    }

    @Test("A set logged on either device shows on the other, with the same rest")
    func backAndForth() async throws {
        let link = try await start()
        #expect(wire.watchAppOpens.withLock { $0 } == 1)
        let first = try #require(watch.live?.currentSet)
        watch.tap(.log(first))
        #expect(await eventually { session.workoutSession?.sets.count == 1 })
        #expect(await eventually { agree() })
        watch.tap(.extendRest(by: 15))
        #expect(await eventually { session.workoutSession?.sets.last?.restAdjustment == 15 })
        session.skipRest(at: .now)
        try logOnPhone()
        #expect(await eventually { watch.live?.workoutSession.sets.count == 2 })
        #expect(await eventually { agree() })
        _ = link
    }

    @Test("Two sets logged on the wrist out of reach arrive once each, at the wrist's times")
    func outOfReach() async throws {
        let link = try await start()
        wire.cut()
        let first = try #require(watch.live?.currentSet)
        watch.tap(.log(first))
        watch.tap(.skipRest)
        let second = try #require(watch.live?.currentSet)
        watch.tap(.log(second))
        #expect(await eventually { !watch.isPhoneInReach })
        #expect(session.workoutSession?.sets.isEmpty == true)
        let wrist = try #require(watch.live?.workoutSession.sets.map(\.loggedAt))

        // The link comes back, and says so more than once: each brings the held taps again.
        wire.connect()
        wire.connect()
        #expect(await eventually { agree() })
        #expect(session.workoutSession?.sets.map(\.loggedAt) == wrist)
        #expect(session.workoutSession?.sets.map(\.planned) == [first, second])
        #expect(watch.isPhoneInReach)
        _ = link
    }

    @Test("Sets logged on the wrist while the phone app is asleep show once each when it wakes")
    func phoneAsleep() async throws {
        let link = try await start()
        wire.sleepPhone()
        let sends = wire.watchSends.withLock { $0 }
        let first = try #require(watch.live?.currentSet)
        watch.tap(.log(first))
        watch.tap(.extendRest(by: 15))
        watch.tap(.skipRest)
        let second = try #require(watch.live?.currentSet)
        watch.tap(.log(second))
        #expect(await eventually { wire.watchSends.withLock { $0 } >= sends + 4 })
        #expect(session.workoutSession?.sets.isEmpty == true)
        let wrist = try #require(watch.live?.workoutSession.sets)

        wire.wakePhone()
        #expect(await eventually { agree() })
        // Each tap was sent with those before it, so the phone heard the first four times.
        let woken = try #require(session.workoutSession?.sets)
        #expect(woken.map(\.planned) == [first, second])
        #expect(woken.map(\.loggedAt) == wrist.map(\.loggedAt))
        #expect(woken.map(\.restAdjustment) == [15, 0])
        #expect(woken.map(\.restSkippedAt) == wrist.map(\.restSkippedAt))
        _ = link
    }

    @Test("A phone app relaunched mid-workout applies no Watch action a second time")
    func relaunchAppliesOnce() async throws {
        var link = try await start()
        // The phone applies the wrist's log and +15, and quits before its answer arrives.
        wire.losesPhoneSends.withLock { $0 = true }
        let first = try #require(watch.live?.currentSet)
        watch.tap(.log(first))
        watch.tap(.extendRest(by: 15))
        #expect(await eventually { session.workoutSession?.sets.first?.restAdjustment == 15 })
        #expect(watch.linked?.pending.count == 2)
        // Stored before the quit: one not yet stored is applied again, as
        // `PhoneLinkStoredTests` checks.
        await session.workoutSessionWritesLanded()
        wire.quitPhone()
        wire.losesPhoneSends.withLock { $0 = false }
        let sent = wire.fromPhone.withLock { $0.count }

        // The same workout, as the store holds it, under a new launch's link.
        link = launchLink()
        wire.connect()
        #expect(await eventually {
            wire.fromPhone.withLock { $0.dropFirst(sent) }.contains {
                if case .state = $0.body {
                    true
                } else {
                    false
                }
            }
        })
        // The wrist holds its taps until the new launch says it has them, so by then it has heard
        // each again.
        #expect(await eventually { agree() })
        #expect(session.workoutSession?.sets.count == 1)
        #expect(session.workoutSession?.sets.first?.restAdjustment == 15)
        _ = link
    }

    @Test("After a phone app relaunch, the wrist still shows what is logged on the phone")
    func relaunchStillHeard() async throws {
        var link = try await start()
        // A few changes on the phone, each a state the Watch takes.
        for seconds in [15, 15, 15] {
            let before = watch.linked?.base?.rev
            session.extendCount(by: seconds, at: .now)
            session.togglePause(at: .now)
            session.togglePause(at: .now)
            #expect(await eventually { watch.linked?.base?.rev != before })
        }
        #expect(await eventually { agree() })
        wire.quitPhone()

        link = launchLink()
        wire.connect()
        try logOnPhone()
        #expect(await eventually { watch.live?.workoutSession.sets.count == 1 })
        #expect(await eventually { agree() })
        _ = link
    }

    /// A set's own numbers travel in the workout session (`steppedOnPhoneLoggedOnWrist`); an
    /// exercise added travels only in the plan, which the phone sends again after an edit.
    @Test("An exercise added on the phone mid-workout shows on the wrist, in its place")
    func editReachesWrist() async throws {
        let link = try await start()
        #expect(await eventually { agree() })
        var edited = session.current
        let pushUp = try #require(Exercise.builtIn(id: "push-up"))
        edited.exercises.append(WorkoutExercise(exercise: pushUp, weightUnit: .pounds))
        session.save(edited)
        let ids = edited.exercises.map(\.exercise.id)
        #expect(await eventually { watch.live?.workout.exercises.map(\.exercise.id) == ids })
        _ = link
    }
}
