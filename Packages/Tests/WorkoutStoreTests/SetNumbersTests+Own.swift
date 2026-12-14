import Foundation
import Testing
@testable import WorkoutStore

/// The set whose turn it is, stepped on its own sheet before its log: held for that set alone,
/// logged at, and dropped where an edit leaves it without a set or a fit.
extension SetNumbersTests {
    static let eightAt35 = SetNumbers(target: .reps(8), weight: Weight(35, .pounds))

    @Test("A set stepped to 8 logs at 8, and its row still plans 10")
    func ownNumbersLog() throws {
        let live = try Self.bench()
        let first = Self.set(live, round: 1)
        let plan = live.workout.exercises[0].plannedNumbers
        let held = try #require(live.handling(
            .did(.change(first, to: Self.eightAt35)),
            at: Self.at(5),
        ))
        #expect(held.numbers(of: first) == Self.eightAt35)
        #expect(held.numbers(of: Self.set(live, round: 2)) == plan)
        #expect(held.workout == live.workout)

        let logged = try #require(held.handling(.did(.log(first)), at: Self.at(10)))
        let stored = try #require(logged.workoutSession.sets.first)
        #expect(stored.numbers == Self.eightAt35)
        #expect(stored.plannedNumbers == plan)
        #expect(logged.workoutSession.ownNumbers == nil)
        #expect(logged.workout.exercises[0].plannedNumbers == plan)
        // A log that says its numbers still wins.
        let told = try #require(held.handling(
            .did(.log(first, done: Self.eightAt30)),
            at: Self.at(10),
        ))
        #expect(told.workoutSession.sets.first?.numbers == Self.eightAt30)
    }

    @Test("A set logged at 8 and held back from the screen still reads 8")
    func ownNumbersWhileHeld() throws {
        let live = try Self.bench()
        let first = Self.set(live, round: 1)
        let logged = try #require(live.handling(
            .did(.log(first, done: Self.eightAt35)),
            at: Self.at(10),
        ))
        let hidden = logged.hiding([first])
        #expect(hidden.currentSet == first)
        #expect(hidden.numbers(of: first) == Self.eightAt35)
    }

    @Test("A change to the current set held at its plan holds nothing, and twice is once")
    func ownNumbersAtPlan() throws {
        let live = try Self.bench()
        let first = Self.set(live, round: 1)
        let plan = live.workout.exercises[0].plannedNumbers
        let held = try #require(live.handling(
            .did(.change(first, to: Self.eightAt35)),
            at: Self.at(5),
        ))
        #expect(held.handling(.did(.change(first, to: Self.eightAt35)), at: Self.at(6)) == held)
        let back = try #require(held.handling(.did(.change(first, to: plan)), at: Self.at(7)))
        #expect(back.workoutSession.ownNumbers == nil)
        #expect(back.numbers(of: first) == plan)
    }

    @Test("A timed set's time is not held; its weight is, and its count's time logs")
    func ownNumbersOnTime() throws {
        var carry = try WorkoutExercise.builtIn("Farmer\u{2019}s carry") { $0.sets = 1 }
        carry.plan.target = .time(seconds: 30)
        carry.plan.weight = Weight(50, .pounds)
        let live = Self.live(Workout(exercises: [carry]))
        let set = try #require(live.currentSet)
        let longer = SetNumbers(target: .time(seconds: 45), weight: Weight(50, .pounds))
        #expect(live.applying(.change(set, to: longer), at: Self.at(5)) == live.workoutSession)
        let lighter = SetNumbers(target: .time(seconds: 45), weight: Weight(40, .pounds))
        let held = try #require(live.handling(.did(.change(set, to: lighter)), at: Self.at(5)))
        #expect(held.numbers(of: set) == SetNumbers(
            target: .time(seconds: 30),
            weight: Weight(40, .pounds),
        ))
    }

    @Test("An edit keeps a set's own numbers unless their set is gone or they stop fitting")
    func ownNumbersThroughEdits() throws {
        let live = try Self.bench()
        let first = Self.set(live, round: 1)
        let held = try #require(live.handling(
            .did(.change(first, to: Self.eightAt35)),
            at: Self.at(5),
        ))
        func edited(_ change: (inout WorkoutExercise) -> Void) throws -> SetOwnNumbers? {
            var workout = held.workout
            change(&workout.exercises[0])
            return try #require(held.handling(.edited(workout), at: Self.at(6)))
                .workoutSession.ownNumbers
        }
        #expect(try edited { $0.plan.target = .reps(12) } == held.workoutSession.ownNumbers)
        #expect(try edited { $0.plan.target = .time(seconds: 30) } == nil)
        #expect(try edited { $0.plan.weight = nil } == nil)
        var removed = held.workout
        removed.exercises.removeAll()
        let gone = held.handling(.edited(removed), at: Self.at(6))
        #expect(gone?.workoutSession.ownNumbers == nil)
    }
}
