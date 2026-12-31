import Foundation
import Testing
@testable import Session
@testable import WorkoutRules
@testable import WorkoutStore

/// The Watch numbers its actions from 1 in each workout, so the phone keeps the highest applied
/// for one workout session only.
extension PhoneLinkTests {
    @Test("The next workout applies the Watch's actions from its first, numbered from 1 again")
    func nextWorkoutCountsAfresh() async throws {
        let workout = WatchFixture.benchWorkout
        let session = AppSession(workout: workout, store: nil, namer: .muscleGroupsOnly)
        let fake = FakeMirror()
        let defaults = try #require(UserDefaults(suiteName: "PhoneLinkTests.\(UUID())"))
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
            // Confirmed, so its number is kept, before the next workout begins.
            #expect(await eventually { fake.states().last?.watchSeq == 1 })
            session.finish()
        }
        _ = link
    }
}
