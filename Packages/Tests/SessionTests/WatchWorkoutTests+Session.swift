import Foundation
import Health
import Synchronization
import Testing
@testable import Session
@testable import WorkoutStore

/// The Watch's own workout session: begun at Start, and ended whenever the workout cannot go on.
extension WatchWorkoutTests {
    @Test("A workout session that fails to begin is ended, not left running")
    func failedBeginEnds() async {
        let ends = Mutex(0)
        let (events, _) = AsyncStream.makeStream(of: MirrorEvent.self)
        let mirror = WorkoutMirror(
            events: events,
            begin: { throw MirrorError.unavailable },
            end: { ends.withLock { $0 += 1 } },
            send: { _ in },
        )
        let watch = WatchWorkout(mirror: mirror, saved: nil, write: { _ in }, haptic: { _ in })
        await watch.start()
        #expect(ends.withLock { $0 } == 1)
    }

    @Test("A phone state that arrives after its workout's end does not bring the workout back")
    func lateStateAfterEnd() async throws {
        let (events, phone) = AsyncStream.makeStream(of: MirrorEvent.self)
        let mirror = WorkoutMirror(events: events, send: { _ in })
        let watch = WatchWorkout(mirror: mirror, saved: nil, write: { _ in }, haptic: { _ in })
        watch.listen()
        let workout = WatchFixture.benchWorkout
        let running = WorkoutSession(workoutID: workout.id, workoutName: "", startedAt: .now)
        let state = LinkState(rev: 1, watchSeq: 0, plan: workout, session: running)
        let id = running.id
        try phone.yield(.received(LinkMessage(session: id, body: .state(state)).encoded()))
        #expect(await eventually { watch.live != nil })
        try phone.yield(.received(LinkMessage(session: id, body: .ended(LinkEnd(nil, at: .now)))
                .encoded()))
        var late = state
        late.rev = 2
        try phone.yield(.received(LinkMessage(session: id, body: .state(late)).encoded()))
        try? await Task.sleep(for: .milliseconds(200))
        #expect(watch.live == nil)
        #expect(watch.linked == nil)
    }
}
