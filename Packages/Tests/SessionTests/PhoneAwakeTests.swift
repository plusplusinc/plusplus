import Foundation
import Health
import Synchronization
import Testing
@testable import Session
@testable import WorkoutStore

/// When the phone runs a workout session of its own, against a fake one.
@MainActor
@Suite("Phone awake")
struct PhoneAwakeTests {
    final nonisolated class FakeAwake: Sendable {
        nonisolated struct State {
            var isRunning = false
            var isPaused = false
            var starts: [UUID] = []
            var recovered: UUID?
        }

        let state: Mutex<State>
        /// The test's time, which `wait` waits on.
        let clock = Mutex(Date.now)
        private let isAllowed: Bool

        init(isAllowed: Bool = true, isLeftOver: Bool = false) {
            self.isAllowed = isAllowed
            state = Mutex(State(isRunning: isLeftOver))
        }

        var now: Date { clock.withLock { $0 } }
        var isRunning: Bool { state.withLock { $0.isRunning } }
        var isPaused: Bool { state.withLock { $0.isPaused } }
        var starts: [UUID] { state.withLock { $0.starts } }
        var recovered: UUID? { state.withLock { $0.recovered } }

        var awake: AwakeSession {
            AwakeSession(
                isAllowed: { self.isAllowed },
                start: { id in
                    self.state.withLock { state in
                        guard !state.isRunning else { return }
                        state = State(isRunning: true, starts: state.starts + [id])
                    }
                },
                setPaused: { isPaused in self.state.withLock { $0.isPaused = isPaused } },
                end: { self.state.withLock { $0.isRunning = false } },
                recover: { id in self.state.withLock { $0.recovered = id } },
                wait: { seconds in
                    let due = self.now + seconds
                    while self.now < due {
                        try await Task.sleep(for: .milliseconds(20))
                    }
                },
            )
        }
    }

    private final nonisolated class OpensWatch: Sendable {
        let value = Mutex(false)
    }

    private let workout = WatchFixture.benchWorkout
    private let session: AppSession
    private let watch = AsyncStream.makeStream(of: MirrorEvent.self)
    private let defaults = UserDefaults(suiteName: "PhoneAwakeTests.\(UUID())")!
    /// Whether the Watch app opens.
    private let opensWatch = OpensWatch()

    init() {
        session = AppSession(workout: workout, store: nil, namer: .muscleGroupsOnly)
    }

    /// The link, its Watch app opening or not, once what it does at launch is done.
    private func link(_ fake: FakeAwake) async -> PhoneLink {
        let link = PhoneLink(
            session: session,
            mirror: WorkoutMirror(
                events: watch.stream,
                openWatchApp: { [opensWatch] in
                    if !opensWatch.value.withLock({ $0 }) {
                        throw MirrorError.unavailable
                    }
                },
                send: { _ in },
            ),
            awake: fake.awake,
            defaults: defaults,
            now: { fake.now },
        )
        await settled(link)
        return link
    }

    /// Every step asked so far done, those they asked for too.
    private func settled(_ link: PhoneLink) async {
        while let step = link.awakeSteps {
            await step.value
            if step == link.awakeSteps { return }
        }
    }

    /// Starts the workout in the fake's time, which only the test moves.
    private func start(_ fake: FakeAwake) {
        session.start(on: workout.id, at: fake.now)
    }

    @Test("With no Watch, one runs from Start to the workout's end, pausing with it")
    func startToEnd() async throws {
        let fake = FakeAwake()
        let link = await link(fake)
        #expect(!fake.isRunning)
        start(fake)
        #expect(await eventually { fake.isRunning })
        #expect(try fake.starts == [#require(session.workoutSession?.id)])
        session.togglePause(at: fake.now + 10)
        await settled(link)
        #expect(fake.isPaused && fake.isRunning)
        session.togglePause(at: fake.now + 20)
        await settled(link)
        #expect(!fake.isPaused)
        session.discard()
        await settled(link)
        #expect(!fake.isRunning)
        #expect(fake.starts.count == 1)
    }

    /// Not with the link gone, a heart rate looked for, or the app relaunched.
    @Test("The Watch joining ends it, and none starts in that workout again")
    func watchJoins() async {
        let fake = FakeAwake()
        let link = await link(fake)
        start(fake)
        #expect(await eventually { fake.isRunning })
        watch.continuation.yield(.connected)
        #expect(await eventually { !fake.isRunning })
        watch.continuation.yield(.disconnected)
        #expect(await eventually { !link.isConnected })
        session.onHeartRateSought?(false)
        link.comeForward()
        await settled(link)
        #expect(fake.starts.count == 1)

        let relaunched = FakeAwake()
        let second = await self.link(relaunched)
        second.comeForward()
        await settled(second)
        #expect(relaunched.starts.isEmpty)
    }

    @Test("While the Watch app may still open none starts; once it brought no Watch, one does")
    func watchNeverJoins() async {
        let fake = FakeAwake()
        opensWatch.value.withLock { $0 = true }
        let link = await link(fake)
        start(fake)
        link.comeForward()
        await settled(link)
        #expect(!fake.isRunning)
        fake.clock.withLock { $0 += PhoneLink.openWait }
        #expect(await eventually { fake.isRunning })
    }

    @Test("The Watch app opening again, for a Watch back in reach, ends it first")
    func watchOpensLate() async throws {
        let fake = FakeAwake()
        let link = await link(fake)
        start(fake)
        #expect(await eventually { fake.isRunning && link.bringUp.asked != nil })
        opensWatch.value.withLock { $0 = true }
        let asked = try #require(link.bringUp.asked)
        link.openForOneNeverHad(asked.session, answering: asked.ask)
        await settled(link)
        #expect(!fake.isRunning)
        fake.clock.withLock { $0 += PhoneLink.openWait }
        #expect(await eventually { fake.isRunning })
    }

    @Test("With Health off or never asked, none starts")
    func notAllowed() async {
        let fake = FakeAwake(isAllowed: false)
        let link = await link(fake)
        start(fake)
        #expect(await eventually { !link.isOpeningWatch })
        link.comeForward()
        await settled(link)
        #expect(fake.starts.isEmpty)
    }

    @Test("A workout left open lets go of it with no one there, and keeping going starts one again")
    func leftOpen() async {
        let fake = FakeAwake()
        let link = await link(fake)
        start(fake)
        #expect(await eventually { fake.isRunning })
        fake.clock.withLock { $0 += LeftOpen.limit + 1 }
        #expect(await eventually { !fake.isRunning })
        session.keepOpen(at: fake.now)
        await settled(link)
        #expect(fake.isRunning)
    }

    @Test("One a killed app left ends with no workout in progress, and goes on with one, as paused")
    func leftOver() async {
        let ended = FakeAwake(isLeftOver: true)
        let first = await link(ended)
        #expect(!ended.isRunning)

        let going = FakeAwake(isLeftOver: true)
        start(going)
        session.togglePause(at: going.now + 10)
        let second = await link(going)
        #expect(going.isRunning && going.isPaused)
        #expect(going.starts.isEmpty)
        #expect(going.recovered == session.workoutSession?.id)
        _ = (first, second)
    }

    @Test("A launch partway through a workout, with none left running, starts one")
    func launchedPartway() async throws {
        let fake = FakeAwake()
        start(fake)
        let link = await link(fake)
        #expect(fake.isRunning)
        #expect(try fake.starts == [#require(session.workoutSession?.id)])
        _ = link
    }
}
