import Foundation
import Testing
@testable import WorkoutStore

/// A set done a side at a time, its sides' numbers changed while the workout runs.
extension SetNumbersTests {
    @Test("The side whose turn it is logs at its own numbers, and the other side at the plan's")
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
            Self.eightAt30, live.workout.exercises[0].plannedNumbers(round: 1),
        ])
    }
}
