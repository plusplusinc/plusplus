import Foundation
import Testing
@testable import WorkoutStore

/// Which plan the phone's state goes with (`LinkState.planRev`): a Watch that missed it asks
/// again, and one paired with an older build, either way, reads and behaves as before.
@Suite("Linked workout, plan")
struct LinkedWorkoutPlanTests {
    @Test("A state that overtook its plan's leaves the Watch asking, until the plan comes")
    func overtakenPlan() {
        let (live, _) = WatchFixture.set.live
        let id = live.workoutSession.id
        var linked = LinkedWorkout()
        linked.take(
            LinkState(rev: 2, watchSeq: 0, plan: nil, planRev: 1, session: live.workoutSession),
            for: id,
        )
        linked.take(
            LinkState(
                rev: 1,
                watchSeq: 0,
                plan: live.workout,
                planRev: 1,
                session: live.workoutSession,
            ),
            for: id,
        )
        #expect(linked.live == nil)
        #expect(linked.lacksPlan)

        linked.take(
            LinkState(
                rev: 3,
                watchSeq: 0,
                plan: live.workout,
                planRev: 3,
                session: live.workoutSession,
            ),
            for: id,
        )
        #expect(linked.live != nil)
        #expect(!linked.lacksPlan)
        linked.take(
            LinkState(rev: 4, watchSeq: 0, plan: nil, planRev: 3, session: live.workoutSession),
            for: id,
        )
        #expect(!linked.lacksPlan)
    }

    @Test("A state from an older phone build, with no plan named, reads, and asks for nothing")
    func olderPhone() throws {
        let (live, _) = WatchFixture.set.live
        let state = LinkState(rev: 1, watchSeq: 0, plan: live.workout, session: live.workoutSession)
        var json = try #require(JSONSerialization.jsonObject(with: JSONEncoder().encode(state))
            as? [String: Any])
        json["planRev"] = nil
        let read = try JSONDecoder().decode(
            LinkState.self,
            from: JSONSerialization.data(withJSONObject: json),
        )
        #expect(read == state)
        var linked = LinkedWorkout()
        linked.take(read, for: live.workoutSession.id)
        #expect(!linked.lacksPlan)
    }

    @Test("A Watch copy saved by an older build, with no plan named, reads")
    func olderWatchFile() throws {
        let (live, _) = WatchFixture.set.live
        var linked = LinkedWorkout()
        linked.take(
            LinkState(
                rev: 1,
                watchSeq: 0,
                plan: live.workout,
                planRev: 1,
                session: live.workoutSession,
            ),
            for: live.workoutSession.id,
        )
        var json = try #require(JSONSerialization.jsonObject(with: JSONEncoder().encode(linked))
            as? [String: Any])
        json["planRev"] = nil
        var base = try #require(json["base"] as? [String: Any])
        base["planRev"] = nil
        json["base"] = base
        let read = try JSONDecoder().decode(
            LinkedWorkout.self,
            from: JSONSerialization.data(withJSONObject: json),
        )
        #expect(read.live == linked.live)
        #expect(!read.lacksPlan)
    }
}
