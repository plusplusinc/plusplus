import Foundation
import Testing
@testable import WorkoutRules
@testable import WorkoutStore

/// Launch after a change on Routine: one that puts a new workout first opens it, and one that
/// leaves the workout up first keeps it.
extension StoreRoutineTests {
    /// Push done Monday, Pull Wednesday: Legs is up on Thursday the 26th.
    private var finishes: [WorkoutFinish] {
        [Week.done(Week.push, 23), Week.done(Week.pull, 25)]
    }

    private func seedDone() async throws -> Store {
        let store = try await seed()
        try await finish(push, on: 23, in: store)
        try await finish(pull, on: 25, in: store)
        return store
    }

    @Test("A change on Routine that leaves the one up first keeps the launch on it")
    func launchAfterAddBelow() async throws {
        let store = try await seedDone()
        #expect(try await launch(on: 26).workout?.id == Week.legs)
        let other = Workout(name: "Unwind")
        try await store.save(other, at: Week.nov(16))
        var plan = try await store.routine().first
        plan.add(other.id, finishes: finishes, now: Week.nov(26, 11))
        try await store.save(plan, at: Week.nov(26, 11))
        #expect(try await launch(on: 26, hour: 12).workout?.id == Week.legs)
    }

    @Test("Shuffle turned on opens its first pick at launch, over one opened before the turn")
    func launchAfterShuffleOn() async throws {
        let store = try await seedDone()
        // Pull, just done, is never Shuffle's first pick.
        try await store.openWorkout(Week.pull, at: Week.nov(26, 9))
        var plan = try await store.routine().first
        plan.choose(.shuffle, finishes: finishes, now: Week.nov(26, 10), calendar: Week.calendar)
        try await store.save(plan, at: Week.nov(26, 10))
        let first = plan.upNext(finishes: finishes, now: Week.nov(26, 11), calendar: Week.calendar)
        #expect(first?.workoutID != Week.pull)
        #expect(try await launch(on: 26, hour: 11).workout?.id == first?.workoutID)
    }

    @Test("Loop turned on, changing what is next, opens its next at launch, over Shuffle's")
    func launchAfterLoopOn() async throws {
        let store = try await seedDone()
        var plan = try await store.routine().first
        plan.choose(.shuffle, finishes: finishes, now: Week.nov(25, 19), calendar: Week.calendar)
        // A draw whose first pick isn't Loop's next, Legs, so turning Loop on changes what is next.
        let seed = try #require(plan.seed)
        let round = try #require((1 ..< 64).first { round in
            var drawn = plan
            drawn.shuffle = Subroutine.Shuffle(
                seed: seed,
                round: round,
                roundStart: Week.nov(25, 19),
            )
            return Week.upNext(drawn, finishes, on: 26)?.workoutID != Week.legs
        })
        plan.shuffle = Subroutine.Shuffle(seed: seed, round: round, roundStart: Week.nov(25, 19))
        try await store.save(plan, at: Week.nov(25, 19))
        let shuffled = try #require(Week.upNext(plan, finishes, on: 26)?.workoutID)
        try await store.openWorkout(shuffled, at: Week.nov(26, 9))
        plan.choose(.loop, finishes: finishes, now: Week.nov(26, 10), calendar: Week.calendar)
        try await store.save(plan, at: Week.nov(26, 10))
        #expect(try await launch(on: 26, hour: 11).workout?.id == Week.legs)
    }
}
