import Foundation
import Testing
@testable import WorkoutStore

/// A change to a logged set's numbers at the edges: the set after it, a superset's round, and
/// a timed set logged early.
extension SetNumbersTests {
    @Test("After a change to a logged set, the next set logs at the row's plan")
    func nextSetLogsThePlanAfterAChange() throws {
        let bench = try Self.bench()
        let plan = bench.workout.exercises[0].plannedNumbers(round: 1)
        let live = try Self.logged(bench, [Self.set(bench, round: 1)])
        let changed = try #require(live.handling(
            .did(.change(Self.set(bench, round: 1), to: Self.eightAt30)),
            at: Self.at(20),
        ))
        #expect(changed.currentSet == Self.set(bench, round: 2))
        let next = try #require(changed.handling(
            .did(.log(Self.set(bench, round: 2))),
            at: Self.at(80),
        ))
        let sets = next.workoutSession.sets
        #expect(sets.map(\.numbers) == [Self.eightAt30, plan])
        #expect(sets.map(\.plannedNumbers) == [plan, plan])
        #expect(sets.map(\.differsFromPlan) == [true, false])
        #expect(next.workout == bench.workout)
    }

    @Test("A change in a superset's round changes that row's set, and the round goes on")
    func supersetRound() throws {
        let superset = UUID()
        var push = try WorkoutExercise.builtIn("Push-up") { $0.sets = 2 }
        var pull = try WorkoutExercise.builtIn("Pull-up") { $0.sets = 2 }
        push.supersetID = superset
        pull.supersetID = superset
        let start = Self.live(Workout(exercises: [push, pull]))
        let (pushOne, pullOne) = (
            PlannedSet(row: push.id, round: 1, side: nil),
            PlannedSet(row: pull.id, round: 1, side: nil),
        )
        let live = try Self.logged(start, [pushOne, pullOne])
        let six = SetNumbers(target: .reps(6), weight: nil)
        let now = Self.at(90)
        let changed = try #require(live.handling(.did(.change(pullOne, to: six)), at: now))
        #expect(changed.workoutSession.sets.map(\.numbers) == [push.plannedNumbers(round: 1), six])
        #expect(changed.workoutSession.sets[0] == live.workoutSession.sets[0])
        #expect(changed.currentSet == PlannedSet(row: push.id, round: 2, side: nil))
        #expect(changed.situation(at: now) == live.situation(at: now))
    }

    @Test("A timed set logged early, then changed, keeps its count's length and the rest after it")
    func timedSetLoggedEarlyThenChanged() throws {
        let live = try TimedSetTests.started(TimedSetTests.workout(rest: 60))
        let set = try #require(live.currentSet)
        // Counting from 10, logged early at 28: 18 s of 30 done.
        let logged = try #require(live.handling(.did(.log(set)), at: TimedSetTests.at(28)))
        let before = try #require(logged.workoutSession.sets.first)
        #expect(before.numbers.target == .time(seconds: 18))
        let now = TimedSetTests.at(40)
        func change(_ target: SetTarget) throws -> LiveWorkout {
            try #require(logged.handling(
                .did(.change(set, to: SetNumbers(target: target, weight: nil))),
                at: now,
            ))
        }
        let longer = try change(.time(seconds: 25))
        let after = try #require(longer.workoutSession.sets.first)
        #expect(after.numbers.target == .time(seconds: 25))
        #expect(after.plannedNumbers == before.plannedNumbers)
        #expect(after.timeAdded == before.timeAdded)
        #expect(after.loggedAt == before.loggedAt)
        #expect(after.clockWhenLogged == before.clockWhenLogged)
        #expect(longer.loggedCount(of: set) == LoggedCount(length: 30, done: 25))
        #expect(longer.situation(at: now) == logged.situation(at: now))
        // Past its length: nothing is left of the count, never less than nothing.
        #expect(try change(.time(seconds: 50)).loggedCount(of: set)?.left == 0)
        // Reps for a set of time are refused.
        #expect(try change(.reps(10)) == logged)
    }
}
