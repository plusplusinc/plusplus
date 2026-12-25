import Foundation
import Testing
@testable import WorkoutStore

/// What the screen after a workout reads and changes: where a finished workout differs from its
/// plan, what taking what was done makes of the plan, and how it all reads.
@Suite("A workout just finished")
struct FinishedWorkoutTests {
    let start = Date(timeIntervalSinceReferenceDate: 800_000_000)
    let locale = Locale(identifier: "en_US")

    /// `workout` finished 42 minutes after its start, its sets logged a minute apart, each done at
    /// what `done` gives for its row's index and round, or as planned; false from `isLogged`
    /// leaves a set out.
    func finished(
        _ workout: Workout,
        done: (_ row: Int, _ round: Int, _ planned: SetNumbers) -> SetNumbers? = { _, _, _ in nil },
        isLogged: (_ row: Int, _ round: Int) -> Bool = { _, _ in true },
    ) -> FinishedWorkout {
        var workoutSession = WorkoutSession(
            workoutID: workout.id,
            workoutName: workout.name,
            startedAt: start,
        )
        for (index, set) in workout.setOrder.enumerated() {
            guard let row = workout.exercises.firstIndex(where: { $0.id == set.row }),
                  isLogged(row, set.round)
            else { continue }
            let item = workout.exercises[row]
            workoutSession = workoutSession.logging(
                set,
                of: item,
                done: done(row, set.round, item.plannedNumbers(round: set.round)),
                at: start.addingTimeInterval(Double(index + 1) * 60),
            )
        }
        return FinishedWorkout(
            workoutSession: workoutSession.finishing(at: start.addingTimeInterval(42 * 60)),
            workout: workout,
        )
    }

    func bench(sets: Int = 3) throws -> WorkoutExercise {
        try .builtIn("Barbell bench press") {
            $0.sets = sets
            $0.target = .reps(8)
            $0.weight = Weight(135, .pounds)
        }
    }

    func pullUp() throws -> WorkoutExercise {
        try .builtIn("Pull-up") {
            $0.sets = 3
            $0.target = .reps(8)
        }
    }

    func plank() throws -> WorkoutExercise {
        try .builtIn("Plank") {
            $0.sets = 1
            $0.target = .time(seconds: 60)
        }
    }

    @Test("Done as planned: nothing differs, nothing is asked")
    func asPlanned() throws {
        let finished = try finished(Workout(name: "Upper", exercises: [bench(), pullUp()]))
        #expect(finished.differences(locale: locale).isEmpty)
        #expect(finished.notDone.isEmpty)
        #expect(finished.next == finished.workout)
    }

    @Test("Done over a plan then edited to match: nothing to choose, and over the plan it had")
    func planEditedToMatch() throws {
        let before = try finished(Workout(name: "", exercises: [bench()])) { _, _, planned in
            SetNumbers(target: planned.target, weight: Weight(145, .pounds))
        }
        var edited = before.workout
        edited.exercises[0].plan.weight = Weight(145, .pounds)
        let finished = FinishedWorkout(workoutSession: before.workoutSession, workout: edited)
        #expect(finished.differences(locale: locale).isEmpty)
        let exercise = try #require(finished.workoutSession.loggedExercises(in: .builtIn).first)
        #expect(finished.planNote(of: exercise, locale: locale)
            == .init(text: "10\u{00A0}lb over", against: .more))
    }

    @Test("More weight on every set reads as one number, and the plan takes it")
    func moreWeight() throws {
        var finished = try finished(Workout(name: "", exercises: [bench()])) { _, _, planned in
            SetNumbers(target: planned.target, weight: Weight(145, .pounds))
        }
        let difference = try #require(finished.differences(locale: locale).first)
        let part = try #require(difference.parts.first)
        #expect(difference.parts.count == 1)
        #expect(part.planned == "135\u{00A0}lb")
        #expect(part.done == [.init(text: "145", against: .more)])
        #expect(part.doneText == "145\u{00A0}lb")
        #expect(part.direction == .more)

        #expect(finished.next == finished.workout, "the plan stays until asked")
        finished.adopt(difference.id, true)
        let next = finished.next.exercises[0]
        #expect(next.plan.weight == Weight(145, .pounds))
        #expect(next.plan.sets == 3)
        finished.adopt(difference.id, false)
        #expect(finished.next == finished.workout, "a choice taken back leaves nothing")
    }

    @Test("Sets that differ read one by one, and the plan takes each set's own")
    func fewerRepsSetBySet() throws {
        var finished = try finished(Workout(name: "", exercises: [pullUp()])) { _, round, _ in
            SetNumbers(target: .reps(9 - round), weight: nil)
        }
        let difference = try #require(finished.differences(locale: locale).first)
        let part = try #require(difference.parts.first)
        #expect(part.planned == "8\u{00A0}reps")
        #expect(part.done.map(\.text) == ["8", "7", "6"])
        #expect(part.done.map(\.against) == [.same, .less, .less])
        #expect(part.direction == .less)

        finished.adopt(difference.id, true)
        let next = finished.next.exercises[0]
        #expect((1 ... 3).map { next.plannedNumbers(round: $0).target } == [
            .reps(8), .reps(7), .reps(6),
        ])
    }

    @Test("Up on one value and down on the other reads both, each its own way")
    func upAndDown() throws {
        let finished = try finished(Workout(name: "", exercises: [bench()])) { _, _, _ in
            SetNumbers(target: .reps(6), weight: Weight(155, .pounds))
        }
        let parts = try #require(finished.differences(locale: locale).first).parts
        #expect(parts.map(\.doneText) == ["6\u{00A0}reps", "155\u{00A0}lb"])
        #expect(parts.map(\.direction) == [.less, .more])
        let exercise = try #require(finished.workoutSession.loggedExercises(in: .builtIn).first)
        #expect(exercise.sets(locale: locale).allSatisfy { $0.isMore && $0.isLess })
    }

    @Test("Fewer sets than planned is a difference, and the plan can take the fewer")
    func fewerSets() throws {
        var finished = try finished(
            Workout(name: "", exercises: [bench()]),
            isLogged: { _, round in round < 3 },
        )
        let difference = try #require(finished.differences(locale: locale).first)
        #expect(difference.parts.map(\.planned) == ["3\u{00A0}sets"])
        #expect(difference.parts.map(\.doneText) == ["2\u{00A0}sets"])
        let exercise = try #require(finished.workoutSession.loggedExercises(in: .builtIn).first)
        #expect(finished.setsPlanned(of: exercise) == 3)
        #expect(finished.planNote(of: exercise, locale: locale)
            == .init(text: "1\u{00A0}set short", against: .less))
        finished.adopt(difference.id, true)
        #expect(finished.next.exercises[0].plan.sets == 2)
        #expect(finished.next.exercises[0].plan.weight == Weight(135, .pounds))
    }

    @Test("A count cut short reads as its time")
    func shortTime() throws {
        let finished = try finished(Workout(name: "", exercises: [plank()])) { _, _, _ in
            SetNumbers(target: .time(seconds: 45), weight: nil)
        }
        let part = try #require(finished.differences(locale: locale).first?.parts.first)
        #expect(part.planned == "1:00")
        #expect(part.doneText == "0:45")
        #expect(part.direction == .less)
    }

    @Test("An exercise with no set done is named, not asked about")
    func notDone() throws {
        let finished = try finished(
            Workout(name: "", exercises: [bench(), pullUp(), plank()]),
            isLogged: { row, _ in row == 0 },
        )
        #expect(finished.differences(locale: locale).isEmpty)
        #expect(finished.notDoneText(locale: locale) == "Not done: Pull-up, Plank")
    }

    @Test("A superset cut short asks once, and its rounds change for every row in it")
    func supersetRounds() throws {
        var workout = try Workout(name: "", exercises: [bench(), pullUp()])
        workout.join(workout.exercises[0].id, .below)
        var finished = finished(workout, isLogged: { _, round in round < 3 })
        let differences = finished.differences(locale: locale)
        #expect(differences.map(\.id) == [workout.exercises[0].id])
        finished.adopt(workout.exercises[0].id, true)
        #expect(finished.next.exercises.map(\.plan.sets) == [2, 2])
    }
}
