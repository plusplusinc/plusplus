import Foundation
import Testing
@testable import WorkoutRules

/// The screen after a workout with sets by distance in it.
extension FinishedWorkoutTests {
    private func run(_ miles: Double, sets: Int = 3) throws -> WorkoutExercise {
        var row = try DistanceTests.row("running", in: .pounds)
        row.plan.sets = sets
        row.plan.target = .distance(Distance(miles, .miles))
        return row
    }

    private func went(_ amount: Double, _ unit: DistanceUnit) -> SetNumbers {
        SetNumbers(target: .distance(Distance(amount, unit)), weight: nil)
    }

    @Test("A set reads a distance and its sheet steps it")
    func reviewDistance() throws {
        var finished = try finished(Workout(name: "", exercises: [run(1)])) { _, round, _ in
            round == 2 ? went(1.5, .miles) : nil
        }
        let sets = try Self.sets(finished, in: .pounds)
        #expect(sets.map(\.label.full) == ["1", "1.5", "1"].map { "\($0)\u{00A0}mi" })
        #expect(sets[1].spoken == "Set 2, 1.5 miles")
        #expect(sets.allSatisfy { $0.editable.map(\.parts) == [[.target]] })

        // As its sheet does: a row at the set's numbers, stepped, and put back in the workout.
        let set = sets[1].id
        var item = try #require(sets[1].editable.first?.row)
        #expect(item.label(of: .target) == "Distance")
        item.step(.target, by: .up)
        finished.workoutSession = finished.workoutSession
            .correcting(set, to: item.plannedNumbers(round: 1))
        #expect(finished.workoutSession.sets[1].numbers == went(1.6, .miles))
    }

    private static func sets(
        _ finished: FinishedWorkout,
        in unit: WeightUnit,
    ) throws -> [ReviewedSet] {
        try #require(
            finished.workoutSession.loggedExercises(in: DistanceTests.list(unit)).first,
        )
        .sets(locale: Locale(identifier: "en_US"))
    }
}
