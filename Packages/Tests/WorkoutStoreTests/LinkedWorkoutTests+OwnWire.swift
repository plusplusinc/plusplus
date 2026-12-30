import Foundation
import Testing
@testable import WorkoutStore

/// The current set's own numbers on the link: `Fixtures/WireV1/state-own-numbers.json` is
/// `state.json` with the session's `own` as the build that added it sends it, the first of the
/// wire's fields a build before it does not know. Never edit the file: a Watch and a phone on
/// different builds meet over it.
extension LinkedWorkoutTests {
    @Test("""
    A state whose current set holds its own numbers reads, is sent whole, and logs at them on \
    the wrist
    """)
    func ownNumbersCrossTheLink() throws {
        let second = PlannedSet(row: Self.row, round: 2, side: nil)
        let own = SetNumbers(target: .reps(3), weight: Weight(40, .pounds))

        // Reads, and encodes back byte for byte: `own` and all.
        let message = try Self.readBack(LinkMessage.self, from: "state-own-numbers")
        guard case let .state(held) = message.body else {
            Issue.record("Expected a state")
            return
        }
        let session = held.session.session
        #expect(session.ownNumbers == SetOwnNumbers(
            set: second,
            target: own.target,
            weight: own.weight,
        ))
        // A session made from the one read sends the same: nothing of `own` is lost in between.
        #expect(WireSession(session) == held.session)

        // The wrist's copy shows them on the set whose turn it is, and its log, which names no
        // numbers, logs them; the plan stays.
        var linked = LinkedWorkout()
        linked.take(held, for: session.id)
        let plan = try #require(linked.live?.workout.exercises.first?.plannedNumbers(round: 1))
        #expect(linked.live?.currentSet == second)
        #expect(linked.live?.numbers(of: second) == own)
        linked.act(.log(second), at: Date(timeIntervalSinceReferenceDate: 820_000_100))
        // The log names them, so a phone that heard it late, its own numbers cleared by its
        // Finish, logs them too.
        #expect(linked.pending.last?.action.action == .log(second, done: own))
        let logged = try #require(linked.live?.workoutSession.sets.last)
        #expect(logged.planned == second)
        #expect(logged.numbers == own)
        #expect(logged.plannedNumbers == plan)
        #expect(linked.live?.workoutSession.ownNumbers == nil)
    }

    /// `heart-rate.json` is as the build that added it sends it; never edit it either.
    @Test("The Watch's heart rate reads, and is sent as the build that added it sends it")
    func heartRateCrossesTheLink() throws {
        let message = try Self.readBack(LinkMessage.self, from: "heart-rate")
        guard case let .heartRate(sent) = message.body else {
            Issue.record("Expected a heart rate")
            return
        }
        #expect(sent.reading == HeartRate(
            beatsPerMinute: 124,
            at: Date(timeIntervalSinceReferenceDate: 820_000_000),
        ))
    }

    @Test("A session holding no set's own numbers is sent with no field for them")
    func noOwnNumbersSentAsBefore() throws {
        let (live, _) = Self.onFirstSet
        let object = try JSONSerialization.jsonObject(
            with: JSONEncoder().encode(WireSession(live.workoutSession)),
        )
        #expect(try #require(object as? [String: Any])["own"] == nil)
    }
}
