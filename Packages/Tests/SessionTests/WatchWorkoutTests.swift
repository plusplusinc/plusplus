import Foundation
import Health
import Testing
@testable import Session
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
        case let .count(_, time), let .timed(time, _): time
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

    @Test("A skipped rest, which never reads 0:00, plays its end as it moves on")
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
        #expect(recorder.haptics == [.startInEnded, .setLogged, .restEnded])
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
        #expect(face.middle == .count(label: "Start in", time: "0:04"))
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
