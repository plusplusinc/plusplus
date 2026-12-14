import Foundation
import Testing
@testable import WorkoutStore

/// A set's own numbers on both devices: logged and changed on either, the same on the other.
extension LinkedWorkoutTests {
    static let fourAt40 = SetNumbers(target: .reps(4), weight: Weight(40, .pounds))
    static let threeAt40 = SetNumbers(target: .reps(3), weight: Weight(40, .pounds))

    /// The sets with their fresh ids put aside: each device makes its own at a log.
    static func withoutIDs(_ sets: [LoggedSet]?) -> [LoggedSet]? {
        sets?.map { set in
            var plain = LoggedSet(
                id: UUID(uuid: UUID_NULL),
                row: set.row,
                exerciseID: set.exerciseID,
                exerciseName: set.exerciseName,
                round: set.round,
                side: set.side,
                numbers: set.numbers,
                plannedNumbers: set.plannedNumbers,
                loggedAt: set.loggedAt,
            )
            plain.clockWhenLogged = set.clockWhenLogged
            plain.restAdjustment = set.restAdjustment
            plain.restSkippedAt = set.restSkippedAt
            plain.timeAdded = set.timeAdded
            return plain
        }
    }

    @Test("A set logged at its own numbers on the wrist, then changed there, reads so on the phone")
    func wristLogsAndChanges() throws {
        let (live, now) = Self.onFirstSet
        let session = live.workoutSession.id
        let set = try #require(live.currentSet)
        var linked = LinkedWorkout()
        linked.take(Self.state(live, rev: 1), for: session)
        linked.act(.log(set, done: Self.fourAt40), at: now)
        linked.act(.change(set, to: Self.threeAt40), at: now + 5)

        // The phone hears both through the link, and handles them at the wrist's dates.
        var phone = live
        for action in linked.pending {
            let heard = try #require(action.action.action)
            phone = try #require(phone.handling(.did(heard), at: action.at))
        }
        #expect(phone.workoutSession.sets.first?.numbers == Self.threeAt40)
        #expect(
            Self.withoutIDs(linked.live?.workoutSession.sets)
                == Self.withoutIDs(phone.workoutSession.sets),
        )

        linked.take(Self.state(phone, rev: 2, watchSeq: 2), for: session)
        #expect(linked.pending.isEmpty)
        #expect(linked.live?.workoutSession == phone.workoutSession)
    }

    @Test("A change made on the phone reaches the wrist's copy")
    func phoneChangeReachesWrist() throws {
        let (live, now) = Self.onFirstSet
        let session = live.workoutSession.id
        let set = try #require(live.currentSet)
        let logged = try #require(live.handling(.did(.log(set)), at: now))
        var linked = LinkedWorkout()
        linked.take(Self.state(logged, rev: 1), for: session)
        let changed = try #require(logged.handling(
            .did(.change(set, to: Self.threeAt40)),
            at: now + 30,
        ))
        linked.take(Self.state(changed, rev: 2), for: session)
        #expect(linked.live?.workoutSession.sets.first?.numbers == Self.threeAt40)
        #expect(linked.live?.workoutSession.sets.first?.plannedNumbers
            == logged.workoutSession.sets.first?.plannedNumbers)
    }
}
