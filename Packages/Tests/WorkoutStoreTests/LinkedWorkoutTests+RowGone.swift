import Foundation
import Testing
@testable import WorkoutStore

/// A set logged on the wrist in a row the phone has since removed: the Watch sends it as it
/// logged it (`WireAction.logged`), and the phone keeps it. A build on either side without the
/// field reads the other's messages, and behaves as it did.
extension LinkedWorkoutTests {
    /// The fixture's workout on its first set, a wrist holding it, and the phone's with every
    /// row removed.
    private static func rowGone() -> (wrist: LinkedWorkout, phone: LiveWorkout) {
        let (live, _) = onFirstSet
        var linked = LinkedWorkout()
        linked.take(state(live, rev: 1), for: live.workoutSession.id)
        let phone = LiveWorkout(
            workout: Workout(id: live.workout.id),
            workoutSession: live.workoutSession,
        )
        return (linked, phone)
    }

    /// `action` without `logged`, as a Watch build before it sends it.
    private static func fromOlderWatch(_ action: LinkAction) throws -> LinkAction {
        var json = try #require(JSONSerialization.jsonObject(with: JSONEncoder().encode(action))
            as? [String: Any])
        var sent = try #require(json["action"] as? [String: Any])
        #expect(sent.removeValue(forKey: "logged") != nil)
        json["action"] = sent
        return try JSONDecoder().decode(
            LinkAction.self,
            from: JSONSerialization.data(withJSONObject: json),
        )
    }

    /// What a phone build before `logged` reads of an action.
    private struct OlderAction: Decodable {
        struct Wire: Decodable {
            var kind: String
            var set: WireSet?
            var target: WireTarget?
            var weight: WireWeight?
        }

        var seq: Int
        var action: Wire
    }

    @Test("A set of a row gone is kept under its exercise's name, at the numbers done, once")
    func setOfRowGoneKept() throws {
        var (linked, phone) = Self.rowGone()
        let now = Self.onFirstSet.1
        let set = try #require(linked.live?.currentSet)
        let plan = try #require(linked.live?.workout.exercises.first?.plannedNumbers(round: 1))
        let exercise = try #require(linked.live?.workout.exercises.first?.exercise)
        linked.act(.log(set, done: Self.fourAt40), at: now)
        linked.act(.change(set, to: Self.threeAt40), at: now + 5)
        // Over the wire, as the phone reads it.
        let heard = try JSONDecoder().decode(
            [LinkAction].self,
            from: JSONEncoder().encode(linked.pending),
        )
        for _ in 1 ... 2 {
            for action in heard {
                phone.workoutSession = try #require(phone.applying(action))
            }
        }
        #expect(phone.workoutSession.sets.count == 1)
        let kept = try #require(phone.workoutSession.sets.first)
        #expect(kept.planned == set)
        #expect(kept.exerciseID == exercise.id)
        #expect(kept.exerciseName == exercise.name)
        #expect(kept.numbers == Self.threeAt40)
        #expect(kept.plannedNumbers == plan)
        #expect(kept.loggedAt == now)
        #expect(kept.clockWhenLogged == phone.workoutSession.tick(before: now))
    }

    @Test("The phone's plan with the row gone, heard before its confirmation, keeps the set here")
    func wristKeepsItsSet() throws {
        var (linked, phone) = Self.rowGone()
        let now = Self.onFirstSet.1
        let set = try #require(linked.live?.currentSet)
        linked.act(.log(set), at: now)
        linked.take(Self.state(phone, rev: 2), for: phone.workoutSession.id)
        #expect(linked.live?.workoutSession.sets.map(\.planned) == [set])
    }

    @Test(
        "The set last logged here, before it or after, stays the last, and its rest goes on",
        arguments: [10.0, -5],
    )
    func restHereGoesOn(phoneLogged: Double) throws {
        let (live, now) = Self.onFirstSet
        let row = try #require(live.workout.exercises.first)
        let first = try #require(live.currentSet)
        // The wrist's set, of a row only it still holds.
        let gone = PlannedSet(row: UUID(), round: 1, side: nil)
        let logged = LoggedSet(
            row: gone.row,
            exerciseID: "gone",
            exerciseName: "Gone",
            round: 1,
            side: nil,
            numbers: Self.fourAt40,
            plannedNumbers: Self.fourAt40,
            loggedAt: now,
        )
        var action = LinkAction(seq: 1, at: now, action: .log(gone))
        action.action.logged = WireLogged(logged)

        var phone = live
        phone.workoutSession = live.logging(first, of: row, at: now + phoneLogged)
        let rest = try #require(phone.rest())
        phone.workoutSession = try #require(phone.applying(action))
        #expect(phone.workoutSession.sets.map(\.planned) == [gone, first])
        #expect(phone.rest() == rest)
    }

    @Test("An older Watch's set of a row gone is dropped, and of a row still here logs, as before")
    func olderWatch() throws {
        var (linked, phone) = Self.rowGone()
        let now = Self.onFirstSet.1
        let set = try #require(linked.live?.currentSet)
        let live = try #require(linked.live)
        linked.act(.log(set), at: now)
        let old = try Self.fromOlderWatch(#require(linked.pending.first))
        #expect(!phone.isAppliedWhole(old))
        #expect(phone.applying(old) == phone.workoutSession)
        #expect(SituationWalkTests.Walk.isSame(live.applying(old), linked.live?.workoutSession))
    }

    @Test("An older phone reads the log as before: the same set, with no numbers it did not have")
    func olderPhoneReadsLog() throws {
        var (linked, _) = Self.rowGone()
        let now = Self.onFirstSet.1
        let set = try #require(linked.live?.currentSet)
        linked.act(.log(set), at: now)
        let data = try JSONEncoder().encode(#require(linked.pending.first))
        let read = try JSONDecoder().decode(OlderAction.self, from: data)
        #expect(read.seq == 1)
        #expect(read.action.kind == "log")
        #expect(read.action.set == WireSet(set))
        #expect(read.action.target == nil)
        #expect(read.action.weight == nil)
    }

    @Test("A set of a row still here logs by the phone's plan, not by the wrist's copy of it")
    func rowStillHere() throws {
        var (linked, _) = Self.rowGone()
        let now = Self.onFirstSet.1
        let set = try #require(linked.live?.currentSet)
        var phone = try #require(linked.live)
        linked.act(.log(set), at: now)
        var workout = phone.workout
        var row = try #require(workout.exercises.first)
        row.plan.target = .reps(11)
        workout.update(row)
        phone = LiveWorkout(workout: workout, workoutSession: phone.workoutSession)
        let action = try #require(linked.pending.first)
        #expect(!phone.isAppliedWhole(action))
        #expect(phone.applying(action)?.sets.first?.numbers.target == .reps(11))
    }
}
