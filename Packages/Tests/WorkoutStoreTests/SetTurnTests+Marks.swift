import Foundation
import Testing
@testable import WorkoutStore

/// Where the Watch's crown stops: close together at small numbers, further apart at large ones.
extension SetTurnTests {
    /// Every number `part` stops at turned up from its least by `steps`, one detent at a time.
    private static func stops(
        _ live: LiveWorkout,
        _ part: PlanPart,
        steps: Int,
        amount: (SetNumbers) -> Double?,
    ) throws -> [Double] {
        let set = try #require(live.currentSet)
        let least = live.turns(part, of: set).lowerBound
        return try (0 ... steps).map {
            let numbers = try turned(live, part, by: least + $0)
            return try #require(amount(numbers))
        }
    }

    /// The built-in `id` at `weight`, its first set up.
    private static func holding(_ weight: Weight, _ id: String) throws -> LiveWorkout {
        let exercise = try #require(Exercise.builtIn(id: id))
        var row = WorkoutExercise(exercise: exercise, weightUnit: weight.unit)
        row.plan.weight = weight
        return SetNumbersTests.live(Workout(exercises: [row]))
    }

    @Test("A held weight goes by a pound, then 2.5, then 5; by half a kilogram, then 1, then 2")
    func heldWeight() throws {
        let pounds = try Self.stops(
            Self.holding(Weight(20, .pounds), "goblet-squat"), .weight, steps: 33,
        ) { $0.weight?.amount }
        #expect(pounds == (0 ... 15).map(Double.init)
            + Array(stride(from: 17.5, through: 50, by: 2.5)) + [55, 60, 65, 70])

        let kilograms = try Self.stops(
            Self.holding(Weight(10, .kilograms), "goblet-squat"), .weight, steps: 28,
        ) { $0.weight?.amount }
        #expect(kilograms == Array(stride(from: 0, through: 5, by: 0.5))
            + (6 ... 20).map(Double.init) + [22, 24, 26])
    }

    @Test("A distance goes by a tenth of a mile to 5, a half to 20, then a mile")
    func distanceBands() throws {
        let live = try Self.going(Distance(1, .miles))
        let set = try #require(live.currentSet)
        for (from, steps, to) in [(1, 40, 5), (1, 41, 5.5), (1, 70, 20), (1, 71, 21)] {
            #expect(
                try Self.turned(live, .target, by: steps).target
                    == .distance(Distance(to, .miles)),
                "from \(from)",
            )
        }
        #expect(live.turns(.target, of: set).upperBound == 250)
    }

    @Test("Down from any stop is the one below it, across every change of step", arguments: [
        PlanPart.target, .weight,
    ])
    func downRetracesUp(part: PlanPart) throws {
        let live = part == .weight ? try Self.holding(Weight(45, .pounds), "goblet-squat")
            : try Self.going(Distance(4, .miles))
        let item = try #require(live.workout.exercises.first)
        let start = item.amount(of: part)
        let marks = try #require(item.crownMarks(of: part, planned: start))
        let up = Array(sequence(first: start) { marks.next(from: $0, .up) })
        let down = Array(sequence(first: marks.range.upperBound) { marks.next(from: $0, .down) })
        #expect(up == Array(down.prefix(up.count).reversed()))
    }

    @Test("The planned number is a stop wherever it falls, so a turn away comes back to it")
    func plannedIsAStop() throws {
        var live = try Self.holding(Weight(53, .pounds), "goblet-squat")
        let set = try #require(live.currentSet)
        let up = try #require(live.turning(.weight, of: set, by: 1))
        live.workoutSession = try #require(live.applying(up, at: SetNumbersTests.at(5)))
        #expect(live.numbers(of: set)?.weight == Weight(55, .pounds))
        #expect(try Self.turned(live, .weight, by: -1).weight == Weight(53, .pounds))
        #expect(try Self.turned(live, .weight, by: -2).weight == Weight(50, .pounds))
    }

    @Test("Back on a plan set in the other unit is that plan, not one rounded near it")
    func plannedInTheOtherUnit() throws {
        var live = try Self.going(Distance(1, .miles), in: .kilograms)
        let set = try #require(live.currentSet)
        let up = try #require(live.turning(.target, of: set, by: 1))
        live.workoutSession = try #require(live.applying(up, at: SetNumbersTests.at(5)))
        #expect(try Self.turned(live, .target, by: -1).target
            .isSame(as: .distance(Distance(1, .miles))))
    }
}
