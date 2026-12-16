import Foundation
import Testing
@testable import WorkoutStore

/// The rest of what the build before a set could carry its own numbers sent and saved, as that
/// build wrote it (`main` at #359) into `Fixtures/WireV1`: every action it had, a state whose
/// sets have sides, a weight, and a time, the end of a workout, and a Watch's saved copy
/// holding four actions. Each reads, and encodes back byte for byte (`readBack`). Never edit
/// those files.
extension LinkedWorkoutTests {
    @Test("Every kind of message and a Watch's saved copy from before a set's own numbers read")
    func readsEveryKindBeforeNumbers() throws {
        let actions = try Self.readBack(LinkMessage.self, from: "every-action")
        guard case let .actions(sent) = actions.body else {
            Issue.record("Expected actions")
            return
        }
        let heard = sent.compactMap(\.action.action)
        #expect(heard.count == 10)
        guard case let .log(sided, done: none) = heard[0],
              case let .beginCount(count) = heard[5]
        else {
            Issue.record("Expected a log first and a count begun sixth")
            return
        }
        #expect(sided.side == .left)
        #expect(none == nil)
        #expect(heard[1] == .log(count.set))
        #expect(count.startClock == 4.5)
        #expect(count.added == 15)
        #expect(heard[2 ... 4] == [.skipRest, .extendRest(by: 15), .extendCount(by: 15)])
        #expect(heard[6...] == [.pause, .resume, .finish, .discard])

        let state = try Self.readBack(LinkMessage.self, from: "state-sides-and-time")
        guard case let .state(held) = state.body else {
            Issue.record("Expected a state")
            return
        }
        let sets = held.session.session.sets
        #expect(sets.map(\.side) == [.left, .right, nil])
        #expect(sets.map(\.numbers.weight) == [Weight(20, .kilograms), Weight(20, .kilograms), nil])
        #expect(sets.map(\.plannedNumbers.target) == [
            sets[0].numbers.target, sets[0].numbers.target, .time(seconds: 30),
        ])
        #expect(sets[2].numbers.target == .time(seconds: 8))
        #expect(sets.map(\.restAdjustment) == [0, 0, 15])
        #expect(sets.map(\.differsFromPlan) == [false, false, true])

        let ended = try Self.readBack(LinkMessage.self, from: "ended")
        #expect(ended.body == .ended(LinkEnd(
            finished: true,
            name: "Push day",
            sets: 3,
            elapsed: 600,
        )))

        let linked = try Self.readBack(LinkedWorkout.self, from: "linked-four-pending")
        #expect(linked.pending.compactMap(\.action.action).count == 4)
        #expect(linked.live?.workoutSession.sets.count == 4)
    }
}
