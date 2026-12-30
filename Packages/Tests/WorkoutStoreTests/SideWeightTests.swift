import Foundation
import Testing
@testable import WorkoutStore

/// The weight a set's right side is up at: its left's, as done, until a person sets its own or the
/// exercise is planned at another.
@Suite("The right side's weight")
struct SideWeightTests {
    /// Three sets of 10 a side at 30 lb, the first set's left logged at 10 × `pounds`.
    private static func live(leftAt pounds: Double) throws -> LiveWorkout {
        let live = try SetNumbersTests.live(Workout(exercises: [.builtIn("Dumbbell row") {
            $0.sets = 3
            $0.target = .reps(10)
            $0.weight = Weight(30, .pounds)
        }]))
        return try did(.log(left(live), done: numbers(10, pounds)), live)
    }

    private static func left(_ live: LiveWorkout) -> PlannedSet {
        SetNumbersTests.set(live, round: 1, side: .left)
    }

    private static func right(_ live: LiveWorkout) -> PlannedSet {
        SetNumbersTests.set(live, round: 1, side: .right)
    }

    private static func numbers(_ reps: Int, _ pounds: Double) -> SetNumbers {
        SetNumbers(target: .reps(reps), weight: Weight(pounds, .pounds))
    }

    private static func did(
        _ action: LiveWorkoutAction,
        _ live: LiveWorkout,
    ) throws -> LiveWorkout {
        try #require(live.handling(.did(action), at: SetNumbersTests.at(10)))
    }

    private static func planning(_ pounds: Double, _ live: LiveWorkout) throws -> LiveWorkout {
        var workout = live.workout
        workout.exercises[0].plan.weight = Weight(pounds, .pounds)
        return try #require(live.handling(.edited(workout), at: SetNumbersTests.at(12)))
    }

    /// The right's numbers, which a log that names none is checked to log it at.
    private static func rightNumbers(_ live: LiveWorkout) throws -> SetNumbers {
        let numbers = try #require(live.numbers(of: right(live)))
        let logged = try did(.log(right(live)), live)
        #expect(logged.workoutSession.sets.last?.numbers == numbers)
        return numbers
    }

    @Test("It is the left's as corrected, its reps the plan's; the next set is the plan's")
    func followsCorrection() throws {
        var live = try Self.live(leftAt: 30)
        #expect(try Self.rightNumbers(live) == Self.numbers(10, 30))
        live = try Self.did(.change(Self.left(live), to: Self.numbers(8, 35)), live)
        #expect(try Self.rightNumbers(live) == Self.numbers(10, 35))
        live = try Self.did(.change(Self.left(live), to: Self.numbers(8, 30)), live)
        #expect(try Self.rightNumbers(live) == Self.numbers(10, 30))
        live = try Self.did(.change(Self.left(live), to: Self.numbers(8, 25)), live)
        live = try Self.did(.log(Self.right(live)), live)
        #expect(try live.numbers(of: #require(live.currentSet)) == Self.numbers(10, 30))
    }

    @Test("Planned at another weight between the sides, it is the plan's")
    func followsPlanChange() throws {
        var live = try Self.planning(40, Self.live(leftAt: 25))
        #expect(try Self.rightNumbers(live) == Self.numbers(10, 40))
        live = try Self.did(.change(Self.left(live), to: Self.numbers(10, 35)), live)
        #expect(try Self.rightNumbers(live) == Self.numbers(10, 40))
    }

    @Test("Set by a person, it stays, the plan's own number too", arguments: [28.0, 30])
    func ownStays(pounds: Double) throws {
        var live = try Self.live(leftAt: 25)
        live = try Self.did(.change(Self.right(live), to: Self.numbers(10, pounds)), live)
        #expect(try Self.rightNumbers(live) == Self.numbers(10, pounds))
        // The left passes through the same weight, and the right's reps change there.
        live = try Self.did(.change(Self.left(live), to: Self.numbers(10, pounds)), live)
        live = try Self.did(.change(Self.right(live), to: Self.numbers(7, pounds)), live)
        live = try Self.did(.change(Self.left(live), to: Self.numbers(10, 35)), live)
        #expect(try Self.rightNumbers(live) == Self.numbers(7, pounds))
        #expect(try Self.rightNumbers(Self.planning(40, live)) == Self.numbers(7, pounds))
    }

    @Test("With its reps alone changed, its weight still follows the left")
    func repsAlone() throws {
        var live = try Self.live(leftAt: 25)
        live = try Self.did(.change(Self.right(live), to: Self.numbers(8, 25)), live)
        live = try Self.did(.change(Self.left(live), to: Self.numbers(10, 35)), live)
        #expect(try Self.rightNumbers(live) == Self.numbers(8, 35))
    }

    @Test("Turned by the crown to the plan's number it stays there; back on the left's it follows")
    func crown() throws {
        var live = try Self.live(leftAt: 26)
        func turn(_ steps: Int) throws {
            let action = try #require(live.turning(.weight, of: Self.right(live), by: steps))
            live = try Self.did(action, live)
        }
        try turn(1)
        #expect(try Self.rightNumbers(live) == Self.numbers(10, 27.5))
        try turn(1)
        #expect(try Self.rightNumbers(live) == Self.numbers(10, 30))
        try turn(-2)
        #expect(try Self.rightNumbers(live) == Self.numbers(10, 26), "The left's is a stop")
        live = try Self.did(.change(Self.left(live), to: Self.numbers(10, 35)), live)
        #expect(try Self.rightNumbers(live) == Self.numbers(10, 35))
    }

    @Test("Logged at the plan's number and held back from the screen, it reads as logged")
    func whileHeld() throws {
        let live = try Self.live(leftAt: 25)
        let logged = try Self.did(.log(Self.right(live), done: Self.numbers(10, 30)), live)
        #expect(logged.hiding([Self.right(live)]).numbers(of: Self.right(live))
            == Self.numbers(10, 30))
    }

    @Test("The left logged in pounds, the exercise then in kilograms: the same weight in kilograms")
    func otherUnit() throws {
        var live = try Self.live(leftAt: 25)
        let row = live.workout.exercises[0]
        live.workout.exercises[0] = WorkoutExercise(
            id: row.id,
            exercise: row.exercise.weighed(in: .kilograms),
            plan: row.plan,
        )
        let weight = try #require(Self.rightNumbers(live).weight)
        #expect(weight.unit == .kilograms)
        #expect(weight.isSameMass(as: Weight(25, .pounds)))
        #expect(live.workoutSession.sets.first?.numbers.weight == Weight(25, .pounds))
    }

    @Test("A log on the Watch logs it at the left's weight, there and on the phone")
    func fromTheWatch() throws {
        let phone = try Self.live(leftAt: 25)
        var watch = LinkedWorkout(alone: phone.workout, startedAt: WatchFixture.start)
        watch.act(
            .log(Self.left(phone), done: Self.numbers(10, 25)),
            at: WatchFixture.start + 10,
        )
        watch.act(.log(Self.right(phone)), at: WatchFixture.start + 20)
        #expect(watch.live?.workoutSession.sets.last?.numbers == Self.numbers(10, 25))
        let sent = try #require(watch.pending.last)
        #expect(phone.applying(sent)?.sets.last?.numbers == Self.numbers(10, 25))
    }

    @Test(
        "The left taken back: it is up at the plan's, and the right's own numbers go too",
        arguments: [nil, 28.0],
    )
    func leftTakenBack(own: Double?) throws {
        var live = try Self.live(leftAt: 25)
        if let own {
            live = try Self.did(.change(Self.right(live), to: Self.numbers(7, own)), live)
            #expect(live.workoutSession.ownNumbers != nil)
        }
        let offer = try #require(live.unlogOffer(for: Self.right(live)))
        live = try Self.did(.unlog(offer.set), live)
        #expect(live.currentSet == Self.left(live))
        #expect(live.workoutSession.sets.isEmpty)
        #expect(live.workoutSession.ownNumbers == nil)
        #expect(live.numbers(of: Self.left(live)) == Self.numbers(10, 30))
        live = try Self.did(.log(Self.left(live)), live)
        #expect(try Self.rightNumbers(live) == Self.numbers(10, 30))
    }
}
