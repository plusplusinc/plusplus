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
        let plan = live.workout.exercises[0].plannedNumbers(round: 1)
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
        #expect(logged.workout.exercises[0].plannedNumbers(round: 1) == plan)
        // A log that says its numbers still wins.
        let told = try #require(held.handling(
            .did(.log(first, done: Self.eightAt30)),
            at: Self.at(10),
        ))
        #expect(told.workoutSession.sets.first?.numbers == Self.eightAt30)
    }

    @Test("A row moved ahead of the set drops its own numbers; they never come back to it")
    func ownNumbersMovedPast() throws {
        let push = try WorkoutExercise.builtIn("Push-up") { $0.sets = 3 }
        let live = try Self.live(Workout(exercises: [Self.benchRow(), push]))
        let first = Self.set(live, round: 1)
        let held = try #require(live.handling(
            .did(.change(first, to: Self.eightAt35)),
            at: Self.at(5),
        ))
        var moved = held.workout
        moved.exercises.reverse()
        let edited = try #require(held.handling(.edited(moved), at: Self.at(6)))
        #expect(edited.workoutSession.ownNumbers == nil)
        #expect(edited.numbers(of: first) == live.workout.exercises[0].plannedNumbers(round: 1))
    }

    @Test("A set done a side at a time opens no sheet of its own yet")
    func noSheetPerSide() throws {
        let row = try WorkoutExercise.builtIn("Dumbbell row") { $0.weight = Weight(25, .pounds) }
        let live = Self.live(Workout(exercises: [row]))
        let set = try #require(live.currentSet)
        #expect(live.sheetParts(of: set).isEmpty)
        #expect(live.line(of: row.id).allSatisfy { $0.set == nil })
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
        let plan = live.workout.exercises[0].plannedNumbers(round: 1)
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

    @Test("A set holds as its own only the value changed: the other follows the plan's edits")
    func ownValueAlone() throws {
        let live = try Self.bench()
        let first = Self.set(live, round: 1)
        func raised(_ held: LiveWorkout, _ change: (inout WorkoutExercise) -> Void) throws
            -> SetNumbers?
        {
            var workout = held.workout
            change(&workout.exercises[0])
            return try #require(held.handling(.edited(workout), at: Self.at(6))).numbers(of: first)
        }
        // Reps stepped to 7: a plan raised to 12 × 40 leaves it 7 × 40.
        let reps = try #require(live.handling(
            .did(.change(first, to: SetNumbers(target: .reps(7), weight: Weight(35, .pounds)))),
            at: Self.at(5),
        ))
        #expect(reps.workoutSession.ownNumbers == SetOwnNumbers(set: first, target: .reps(7)))
        #expect(try raised(reps) {
            $0.plan.target = .reps(12)
            $0.plan.weight = Weight(40, .pounds)
        } == SetNumbers(target: .reps(7), weight: Weight(40, .pounds)))
        // Weight stepped to 45: the same plan leaves it 12 × 45.
        let weight = try #require(live.handling(
            .did(.change(first, to: SetNumbers(target: .reps(10), weight: Weight(45, .pounds)))),
            at: Self.at(5),
        ))
        #expect(try raised(weight) {
            $0.plan.target = .reps(12)
            $0.plan.weight = Weight(40, .pounds)
        } == SetNumbers(target: .reps(12), weight: Weight(45, .pounds)))
    }

    @Test("An edit keeps each of a set's own values unless their set is gone or it stops fitting")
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
        #expect(try edited { $0.plan.weight = nil } == SetOwnNumbers(set: first, target: .reps(8)))
        var removed = held.workout
        removed.exercises.removeAll()
        let gone = held.handling(.edited(removed), at: Self.at(6))
        #expect(gone?.workoutSession.ownNumbers == nil)
    }
}
