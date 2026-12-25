import Foundation
import Testing
@testable import WorkoutStore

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

    @Test("Farther on every set reads as one distance, and the plan takes it and gives it back")
    func farther() throws {
        var finished = try finished(Workout(name: "", exercises: [run(1)])) { _, _, _ in
            went(1.5, .miles)
        }
        let difference = try #require(finished.differences(locale: locale).first)
        let part = try #require(difference.parts.first)
        #expect(difference.parts.count == 1)
        #expect(part.planned == "1\u{00A0}mi")
        #expect(part.doneText == "1.5\u{00A0}mi")
        #expect(part.direction == .more)

        finished.adopt(difference.id, true)
        #expect(finished.next.exercises[0].plan.target == .distance(Distance(1.5, .miles)))
        #expect(finished.next.exercises[0].plan.sets == 3)
        finished.adopt(difference.id, false)
        #expect(finished.next == finished.workout, "a choice taken back leaves nothing")
    }

    @Test("Distances that differ read one by one, the plan takes each, and the line marks each")
    func eachDistance() throws {
        let miles = [1, 1.5, 0.8]
        var finished = try finished(Workout(name: "", exercises: [run(1)])) { _, round, _ in
            went(miles[round - 1], .miles)
        }
        let difference = try #require(finished.differences(locale: locale).first)
        let part = try #require(difference.parts.first)
        #expect(part.doneText == "1, 1.5, 0.8\u{00A0}mi")
        #expect(part.done.map(\.against) == [.same, .more, .less])
        #expect(part.direction == nil)
        let sets = try Self.sets(finished, in: .pounds)
        #expect(sets.map(\.isMore) == [false, true, false])
        #expect(sets.map(\.isLess) == [false, false, true])

        finished.adopt(difference.id, true)
        let next = finished.next.exercises[0]
        #expect((1 ... 3).map { next.plannedNumbers(round: $0) }
            == miles.map { went($0, .miles) })
    }

    @Test("In the app's other unit, every distance reads in it, and the plan is taken in it")
    func otherDistanceUnit() throws {
        let stored = try run(1)
        let exercise = try DistanceTests.row("running", in: .kilograms).exercise
        let row = WorkoutExercise(id: stored.id, exercise: exercise, plan: stored.plan)
        var finished = finished(Workout(name: "", exercises: [row])) { _, round, _ in
            // The first two in miles; the last after the app's unit was changed.
            round == 1 ? nil : round == 2 ? went(2, .miles) : went(2, .kilometers)
        }
        let difference = try #require(finished.differences(locale: locale).first)
        let part = try #require(difference.parts.first)
        #expect(part.planned == "1.61\u{00A0}km")
        #expect(part.doneText == "1.61, 3.22, 2\u{00A0}km")
        #expect(part.done.map(\.against) == [.same, .more, .more])

        finished.adopt(difference.id, true)
        let next = finished.next.exercises[0]
        #expect(next.plannedNumbers(round: 1).target.isSame(as: stored.plan.target))
        #expect(next.plannedNumbers(round: 3) == went(2, .kilometers))

        let sets = try Self.sets(finished, in: .kilograms)
        #expect(sets.map(\.done) == ["1.61\u{00A0}km", "3.22\u{00A0}km", "2\u{00A0}km"])
        #expect(sets.map(\.isMore) == [false, true, true])
        #expect(sets[1].spoken.hasSuffix("planned 1.61 kilometers"))
    }

    @Test("Next time's distance set by hand lights a preset it matches, in either unit")
    func ownDistance() throws {
        var finished = try finished(Workout(name: "", exercises: [run(1)])) { _, _, _ in
            went(1.5, .miles)
        }
        let row = finished.workout.exercises[0]
        #expect(finished.partsToSet(of: row.id) == [.target])

        var plan = row.plan
        plan.target = .distance(Distance(1.2, .miles))
        finished.setNext(row.id, plan)
        #expect(finished.next.exercises[0].plan.target == plan.target)
        #expect(finished.preset(of: row.id) == nil)

        plan.target = .distance(Distance(1.5, .miles).shown(in: .kilometers))
        finished.setNext(row.id, plan)
        #expect(finished.preset(of: row.id) == .done)
    }

    @Test("Reps logged before the exercise went by distance ask nothing of its plan")
    func measureChanged() throws {
        let row = try run(1)
        var before = row
        before.plan.target = .reps(10)
        var finished = finished(Workout(name: "", exercises: [before])) { _, _, _ in
            SetNumbers(target: .reps(12), weight: nil)
        }
        finished = FinishedWorkout(
            workoutSession: finished.workoutSession,
            workout: Workout(id: finished.workout.id, name: "", exercises: [row]),
        )
        #expect(finished.differences(locale: locale).isEmpty)
    }

    @Test("A set reads a distance beside its plan, and its sheet steps it")
    func reviewDistance() throws {
        var finished = try finished(Workout(name: "", exercises: [run(1)])) { _, round, _ in
            round == 2 ? went(1.5, .miles) : nil
        }
        let sets = try Self.sets(finished, in: .pounds)
        #expect(sets.map(\.done) == ["1\u{00A0}mi", "1.5\u{00A0}mi", "1\u{00A0}mi"])
        #expect(sets.map(\.isMore) == [false, true, false])
        #expect(sets[1].spoken == "Set 2, 1.5 miles, planned 1 mile")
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
