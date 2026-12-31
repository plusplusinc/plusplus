import Foundation
import Health
import Synchronization
import Testing
@testable import Session
@testable import WorkoutRules
@testable import WorkoutStore

/// The workout on the Watch: its taps, what it keeps on disk, and what it plays on the wrist.
@MainActor
@Suite("Watch workout")
struct WatchWorkoutTests {
    final class Recorder {
        var haptics: [WatchHaptic] = []
        var written: Data?
        var now = WatchFixture.start
    }

    /// A watch on the recorder's clock, which a test moves by hand.
    static func watch(_ recorder: Recorder) -> WatchWorkout {
        WatchWorkout(
            mirror: .unavailable,
            saved: nil,
            write: { recorder.written = $0 },
            haptic: { recorder.haptics.append($0) },
            now: { recorder.now },
        )
    }

    /// Moves the clock to the watch's next wake and lets it run; the wake's date.
    @discardableResult
    static func wake(_ watch: WatchWorkout, _ recorder: Recorder) throws -> Date {
        let wake = try #require(watch.wake)
        recorder.now = wake
        watch.tick()
        return wake
    }

    /// The count the set page draws at `date`.
    static func count(_ watch: WatchWorkout, at date: Date) -> String? {
        switch watch.live?.watchFace(at: date)?.middle {
        case let .count(_, time), let .timed(time): time
        default: nil
        }
    }

    @Test("\"Start in\" and a rest play their end as they read 0:00, once each")
    func countEndsAtZero() throws {
        let recorder = Recorder()
        let watch = Self.watch(recorder)
        watch.runAlone(WatchFixture.demo)
        let startInZero = try Self.wake(watch, recorder)
        #expect(Self.count(watch, at: startInZero) == "0:00")
        #expect(Self.count(watch, at: startInZero - 0.1) == "0:01")
        #expect(recorder.haptics == [.startInEnded])
        // The set begins a second on, with no second haptic.
        try Self.wake(watch, recorder)
        #expect(recorder.haptics == [.startInEnded])
        let set = try #require(watch.live?.currentSet)
        watch.tap(.log(set))
        let restZero = try Self.wake(watch, recorder)
        #expect(Self.count(watch, at: restZero) == "0:00")
        #expect(Self.count(watch, at: restZero - 0.1) == "0:01")
        #expect(recorder.haptics == [.startInEnded, .setLogged, .restEnded])
        try Self.wake(watch, recorder)
        #expect(recorder.haptics == [.startInEnded, .setLogged, .restEnded])
    }

    @Test("A timed set running out plays that alone")
    func timedSetRunsOut() throws {
        let recorder = Recorder()
        let watch = Self.watch(recorder)
        watch.runAlone(WatchFixture.plankWorkout)
        try Self.wake(watch, recorder)
        try Self.wake(watch, recorder)
        #expect(recorder.haptics == [.startInEnded])
        let end = try #require(watch.wake)
        #expect(Self.count(watch, at: end - 0.1) == "0:01")
        try Self.wake(watch, recorder)
        #expect(recorder.haptics == [.startInEnded, .setRanOut])
    }

    @Test("A skipped rest plays nothing as it moves on: the person ended it")
    func skippedRestEnds() throws {
        let recorder = Recorder()
        let watch = Self.watch(recorder)
        watch.runAlone(WatchFixture.demo)
        try Self.wake(watch, recorder)
        try Self.wake(watch, recorder)
        let set = try #require(watch.live?.currentSet)
        watch.tap(.log(set))
        recorder.now += 2
        let skip = recorder.now
        watch.tap(.skipRest)
        let leave = try Self.wake(watch, recorder)
        #expect(abs(leave.timeIntervalSince(skip) - LiveWorkout.skipHold) < 0.01)
        #expect(recorder.haptics == [.startInEnded, .setLogged])
    }

    static func watch(_ recorder: Recorder, at date: Date) -> WatchWorkout {
        WatchWorkout(
            mirror: .unavailable,
            saved: nil,
            write: { recorder.written = $0 },
            haptic: { recorder.haptics.append($0) },
            now: { date },
        )
    }

    @Test("Alone, a workout opens on its first set's \"Start in\", with no key")
    func aloneStartsIn() throws {
        let recorder = Recorder()
        let start = WatchFixture.start
        let watch = Self.watch(recorder, at: start)
        watch.runAlone(WatchFixture.demo)
        let face = try #require(watch.live?.watchFace(at: start + 1))
        #expect(face.middle == .count(label: "Start in", time: "0:09"))
        #expect(face.key == nil)
    }

    @Test("A set logged on the wrist shows at once, plays, and is kept for a relaunch")
    func logOnWrist() throws {
        let recorder = Recorder()
        let start = WatchFixture.start
        let watch = Self.watch(recorder, at: start + 10)
        watch.runAlone(WatchFixture.demo)
        let set = try #require(watch.live?.currentSet)
        watch.tap(.log(set))
        #expect(watch.live?.workoutSession.sets.count == 1)
        #expect(recorder.haptics == [.setLogged])
        let saved = try #require(recorder.written)
        let relaunched = WatchWorkout(
            mirror: .unavailable,
            saved: saved,
            write: { _ in },
            haptic: { _ in },
            now: { start + 11 },
        )
        #expect(relaunched.live?.workoutSession.sets.count == 1)
    }

    /// A workout session that pauses and runs again as a real one does: each change it makes
    /// comes back as an event, as `HKWorkoutSessionDelegate` reports it; a call that changes
    /// nothing reports nothing. With `holdsReports`, the reports wait for `release()`; with
    /// `skipsWhileChanging` too, a call made while a report waits is taken and then skipped, as
    /// a session still changing may skip it: no change, and no report.
    final nonisolated class FakeSession: Sendable {
        let calls = Mutex<[String]>([])
        let isPaused = Mutex(false)
        let held = Mutex<[MirrorEvent]?>(nil)
        let skipsWhileChanging: Bool
        let events: AsyncStream<MirrorEvent>
        let system: AsyncStream<MirrorEvent>.Continuation

        init(holdsReports: Bool = false, skipsWhileChanging: Bool = false) {
            (events, system) = AsyncStream.makeStream(of: MirrorEvent.self)
            self.skipsWhileChanging = skipsWhileChanging
            if holdsReports {
                held.withLock { $0 = [] }
            }
        }

        func release() {
            let reports = held.withLock { held in
                defer { held = nil }
                return held ?? []
            }
            for report in reports {
                system.yield(report)
            }
        }

        var mirror: WorkoutMirror {
            WorkoutMirror(
                events: events,
                run: { _ in self.calls.withLock { $0.append("run") } },
                pause: { self.set(paused: true, call: "pause") },
                resume: { self.set(paused: false, call: "resume") },
                send: { _ in },
            )
        }

        /// The system's own button, the Smart Stack card's.
        func pressCard(paused: Bool) {
            set(paused: paused, call: "card")
        }

        @discardableResult
        private func set(paused: Bool, call: String) -> Bool {
            calls.withLock { $0.append(call) }
            if skipsWhileChanging, held.withLock({ $0?.isEmpty == false }) {
                return true
            }
            let changed = isPaused.withLock { isPaused in
                defer { isPaused = paused }
                return isPaused != paused
            }
            guard changed else { return false }
            let report: MirrorEvent = paused ? .paused(at: .now) : .resumed(at: .now)
            let isHeld = held.withLock { held in
                held?.append(report)
                return held != nil
            }
            if !isHeld {
                system.yield(report)
            }
            return true
        }
    }

    /// A Watch linked to the phone, on `fake`, its workout on its first set.
    static func linkedWatch(_ fake: FakeSession) throws -> WatchWorkout {
        // Past the first set's "Start in", where a pause counts.
        var now = WatchFixture.start + WatchFixture.lead + 4
        let linked = LinkedWorkout(alone: WatchFixture.benchWorkout, startedAt: WatchFixture.start)
        let watch = try WatchWorkout(
            mirror: fake.mirror,
            saved: JSONEncoder().encode(linked),
            write: { _ in },
            haptic: { _ in },
            // Later at each read, so a pause has a length, and is kept.
            now: {
                now += 0.1
                return now
            },
        )
        watch.listen()
        return watch
    }

    /// Waits until `watch` has handled every event `fake` reported before this.
    private static func caughtUp(_ watch: WatchWorkout, with fake: FakeSession) async {
        let reading = HeartRate(beatsPerMinute: 124, at: WatchFixture.start)
        fake.system.yield(.heartRate(reading))
        #expect(await eventually { watch.heartRates.last == reading })
    }

    @Test("The Smart Stack card's pause and play pause and continue the workout, once each")
    func cardPausesWorkout() async throws {
        let fake = FakeSession()
        let watch = try Self.linkedWatch(fake)
        fake.pressCard(paused: true)
        #expect(await eventually { watch.live?.workoutSession.isPaused == true })
        fake.pressCard(paused: false)
        #expect(await eventually { watch.live?.workoutSession.isPaused == false })
        await Self.caughtUp(watch, with: fake)
        // The workout followed; it never called back into the session, which was already there.
        #expect(fake.calls.withLock { $0 } == ["card", "card"])
        #expect(watch.live?.workoutSession.pauses.count == 1)
    }

    @Test("The app's Pause and Continue pause and run the workout session, with no echo")
    func appPausesSession() async throws {
        let fake = FakeSession()
        let watch = try Self.linkedWatch(fake)
        watch.tap(.pause)
        #expect(await eventually { fake.isPaused.withLock { $0 } })
        watch.tap(.resume)
        #expect(await eventually { !fake.isPaused.withLock { $0 } })
        await Self.caughtUp(watch, with: fake)
        // The session's own reports found the workout already there. Its report of Pause may
        // come after Continue, which then asks to run again: never to pause again.
        let calls = fake.calls.withLock { $0 }
        #expect(calls.prefix(2) == ["pause", "resume"])
        #expect(calls.dropFirst(2).allSatisfy { $0 == "resume" })
        #expect(watch.live?.workoutSession.pauses.count == 1)
        #expect(watch.live?.workoutSession.isPaused == false)
    }

    @Test("The session's report of Pause, come after Continue, leaves the workout going")
    func lateEchoLeavesWorkoutGoing() async throws {
        let fake = FakeSession(holdsReports: true)
        let watch = try Self.linkedWatch(fake)
        watch.tap(.pause)
        watch.tap(.resume)
        #expect(await eventually { fake.calls.withLock { $0 } == ["pause", "resume"] })
        fake.release()
        await Self.caughtUp(watch, with: fake)
        #expect(watch.live?.workoutSession.isPaused == false)
        #expect(watch.live?.workoutSession.pauses.count == 1)
        #expect(!fake.isPaused.withLock { $0 })
    }

    @Test("Finish on the wrist shows the finished page's numbers")
    func finishOnWrist() throws {
        let recorder = Recorder()
        let start = WatchFixture.start
        let watch = Self.watch(recorder, at: start + 10)
        watch.runAlone(WatchFixture.demo)
        let set = try #require(watch.live?.currentSet)
        watch.tap(.log(set))
        watch.tap(.finish)
        let ended = try #require(watch.ended)
        #expect(ended.finished)
        #expect(ended.sets == 1)
        #expect(recorder.haptics.last == .finished)
    }
}
