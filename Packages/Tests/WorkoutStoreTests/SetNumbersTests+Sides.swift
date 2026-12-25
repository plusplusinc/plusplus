import Foundation
import Testing
@testable import WorkoutStore

/// A set done a side at a time, its sides' numbers changed while the workout runs.
extension SetNumbersTests {
    /// Three sets of 10 a side at 30 lb.
    private static func rows() throws -> LiveWorkout {
        try live(Workout(exercises: [.builtIn("Dumbbell row") {
            $0.sets = 3
            $0.target = .reps(10)
            $0.weight = Weight(30, .pounds)
        }]))
    }

    private static func numbers(_ reps: Int, _ pounds: Double) -> SetNumbers {
        SetNumbers(target: .reps(reps), weight: Weight(pounds, .pounds))
    }

    private static func did(_ action: WorkoutAction, _ live: LiveWorkout) throws -> LiveWorkout {
        try #require(live.handling(.did(action), at: at(10)))
    }

    private static func labels(_ live: LiveWorkout, resting: Bool = false) -> [String] {
        live.line(of: live.workout.exercises[0].id)
            .map { $0.label(resting: resting, locale: Locale(identifier: "en_US")).full }
    }

    @Test("The side whose turn it is logs at its own numbers; the other, at its weight")
    func ownNumbersOnSide() throws {
        let live = try Self.live(Workout(exercises: [.builtIn("Bulgarian split squat") {
            $0.sets = 3
            $0.target = .reps(10)
            $0.weight = Weight(35, .pounds)
        }]))
        let left = Self.set(live, round: 1, side: .left)
        let right = Self.set(live, round: 1, side: .right)
        var held = try #require(live.handling(
            .did(.change(left, to: Self.eightAt30)),
            at: Self.at(5),
        ))
        #expect(held.numbers(of: left) == Self.eightAt30)
        for set in [left, right] {
            held = try #require(held.handling(.did(.log(set)), at: Self.at(10)))
        }
        #expect(held.workoutSession.sets.map(\.numbers) == [
            Self.eightAt30, Self.numbers(10, 30),
        ])
        #expect(held.workoutSession.ownNumbers == nil)
        #expect(held.numbers(of: Self.set(live, round: 2, side: .left))
            == live.workout.exercises[0].plannedNumbers(round: 2))
    }

    @Test("The left put right after its log leaves the weight the right took from it")
    func laterCorrection() throws {
        let live = try Self.rows()
        let left = Self.set(live, round: 1, side: .left)
        var held = try Self.did(.log(left, done: Self.numbers(10, 25)), live)
        held = try Self.did(.change(left, to: Self.numbers(8, 35)), held)
        #expect(held.numbers(of: left) == Self.numbers(8, 35))
        #expect(held.numbers(of: Self.set(live, round: 1, side: .right)) == Self.numbers(10, 25))
    }

    @Test("A set steps the side it is on, then both, left first; one to come steps none")
    func setsToStep() throws {
        var live = try Self.rows()
        let left = Self.set(live, round: 1, side: .left)
        let right = Self.set(live, round: 1, side: .right)
        #expect(live.setsToStep(in: left) == [left])
        #expect(live.line(of: left.row).map(\.set) == [left, nil, nil])
        #expect(live.sheetRow(of: left)?.exercise.isPerSide == false)
        live = try Self.did(.log(left), live)
        #expect(live.setsToStep(in: right) == [left, right])
        #expect(live.line(of: left.row).map(\.set) == [right, nil, nil])
        live = try Self.did(.log(right), live)
        #expect(live.setsToStep(in: right) == [left, right])
        #expect(live.line(of: left.row).first?.set == left)
    }

    @Test("A timed side not yet logged, with no weight, is not offered")
    func timedSides() throws {
        let plank = try WorkoutExercise.builtIn("Side plank") { $0.sets = 1 }
        let live = Self.live(Workout(exercises: [plank]))
        let left = Self.set(live, round: 1, side: .left)
        #expect(live.setsToStep(in: left).isEmpty)
        #expect(try Self.did(.log(left), live).setsToStep(in: left) == [left])
    }

    @Test("A pair's label names the side it is on; done, both sides' numbers where they differ")
    func pairLabels() throws {
        var live = try Self.rows()
        let left = Self.set(live, round: 1, side: .left)
        let right = Self.set(live, round: 1, side: .right)
        #expect(Self.labels(live) == ["Left", "10×30", "10×30"])
        #expect(Self.labels(live, resting: true) == ["10×30", "10×30", "10×30"])
        live = try Self.did(.log(left), live)
        #expect(Self.labels(live).first == "Right")
        live = try Self.did(.log(right), live)
        #expect(Self.labels(live) == ["10×30", "Left", "10×30"])
        live = try Self.did(.change(right, to: Self.numbers(8, 30)), live)
        #expect(Self.labels(live).first == "10/8×30")
        live = try Self.did(.change(right, to: Self.numbers(8, 25)), live)
        let line = live.line(of: left.row)
        let locale = Locale(identifier: "en_US")
        #expect(line[0].label(resting: false, locale: locale)
            == LineSet.Label(full: "10/8×30/25", short: "10/8"))
        #expect(line[0].spoken(resting: false, locale: locale)
            == "logged, left 10 reps, 30 pounds, right 8 reps, 25 pounds")
        #expect(line[1].spoken(resting: false, locale: locale)
            == "current, left, 10 reps, 30 pounds")
        #expect(line[1].spoken(resting: true, locale: locale) == "next, 10 reps, 30 pounds")
    }
}
