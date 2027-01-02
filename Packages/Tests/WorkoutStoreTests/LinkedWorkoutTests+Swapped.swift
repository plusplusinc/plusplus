import Foundation
import Testing
@testable import WorkoutRules

/// A set logged on the wrist before it heard that the phone put another exercise in the set's
/// row: both devices keep it as the exercise and numbers done.
extension LinkedWorkoutTests {
    /// The fixture's workout with its bench press's first set logged on the wrist, then changed,
    /// and the phone's, its bench press swapped for `name`, which heard neither.
    private static func swapped(
        for name: String,
    ) throws -> (wrist: LinkedWorkout, phone: LiveWorkout) {
        let (live, now) = onFirstSet
        var linked = LinkedWorkout()
        linked.take(state(live, rev: 1), for: live.workoutSession.id)
        let set = try #require(live.currentSet)
        linked.act(.log(set, done: fourAt40), at: now)
        linked.act(.change(set, to: threeAt40), at: now + 5)
        let phone = try #require(live.handling(
            .edited(live.workout.swapped(0, for: name)),
            at: now - 1,
        ))
        return (linked, phone)
    }

    /// The fixture's bench press.
    private static var bench: WorkoutExercise {
        WatchFixture.benchWorkout.exercises[0]
    }

    /// Whether `set` is the bench press's first, as the wrist did it.
    private static func isAsDone(_ set: LoggedSet?) -> Bool {
        set?.exerciseID == bench.exercise.id && set?.exerciseName == bench.exercise.name
            && set?.numbers == threeAt40
            && set?.plannedNumbers == bench.plannedNumbers(round: 1)
            && set?.planned == PlannedSet(row: bench.id, round: 1, side: nil)
    }

    /// One counted in reps, whose plan the wrist's weight doesn't fit, and one timed.
    @Test("It is kept as it was done, once, and the workout goes on", arguments: [
        "Push-up", "Plank",
    ])
    func setBeforeASwap(name: String) throws {
        var (linked, phone) = try Self.swapped(for: name)
        let heard = try JSONDecoder().decode(
            [LinkAction].self,
            from: JSONEncoder().encode(linked.pending),
        )
        #expect(phone.isAppliedWhole(heard[0]))
        let held = phone
        for _ in 1 ... 2 {
            for action in heard {
                phone.workoutSession = try #require(phone.applying(action))
            }
        }
        #expect(phone.workoutSession.sets.count == 1)
        #expect(Self.isAsDone(phone.workoutSession.sets.first))
        #expect(phone.currentSet == PlannedSet(row: Self.bench.id, round: 2, side: nil))
        #expect(phone.rest() != nil)

        // The wrist, once the phone's plan reaches it before its confirmation does.
        linked.take(Self.state(held, rev: 2), for: phone.workoutSession.id)
        let wrist = try #require(linked.live)
        #expect(wrist.workout.exercises.first?.exercise.name == name)
        #expect(Self.isAsDone(wrist.workoutSession.sets.first))
        #expect(wrist.rest() == phone.rest())
    }

    @Test("Heard after the phone's Finish, it joins as it was done")
    func setBeforeASwapHeardLate() throws {
        let (linked, phone) = try Self.swapped(for: "Push-up")
        var finished = phone
        finished.workoutSession = phone.finishing(at: Self.onFirstSet.1 + 120)
        for _ in 1 ... 2 {
            finished.workoutSession = finished.joining(linked.pending)
        }
        #expect(finished.workoutSession.sets.count == 1)
        #expect(Self.isAsDone(finished.workoutSession.sets.first))
    }

    @Test("A set the phone already logged after the swap stays the phone's")
    func setLoggedOnBoth() throws {
        let (linked, phone) = try Self.swapped(for: "Push-up")
        var logged = phone
        let set = try #require(phone.currentSet)
        logged.workoutSession = phone.logging(
            set,
            of: phone.workout.exercises[0],
            at: Self.onFirstSet.1,
        )
        #expect(try logged.applying(#require(linked.pending.first)) == logged.workoutSession)
    }
}
