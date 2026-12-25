import Foundation
import Testing
@testable import WorkoutStore

/// Next time's numbers, for any exercise done, and the line that says them.
extension FinishedWorkoutTests {
    @Test("One done as planned can ask for more next time, and keeps it")
    func nextOnPlan() throws {
        var finished = try finished(Workout(name: "", exercises: [bench(), pullUp()]))
        let row = finished.workout.exercises[0]
        #expect(finished.rowsToSet(of: row.exercise.id) == [row.id])
        #expect(finished.partsToSet(of: row.id) == [.target, .weight])
        #expect(finished.nextText(of: row.exercise.id, locale: locale) == nil)

        var plan = row.plan
        plan.weight = Weight(140, .pounds)
        finished.setNext(row.id, plan)
        #expect(finished.next.exercises[0].plan == plan)
        #expect(finished.next.exercises[1] == finished.workout.exercises[1])
        #expect(finished.differences(locale: locale).isEmpty, "what was done is as it was")
        let text = finished.nextText(of: row.exercise.id, locale: locale)
        #expect(text == .init(text: "140\u{00A0}lb", spoken: "140 pounds"))

        plan.target = .reps(6)
        finished.setNext(row.id, plan)
        #expect(finished.nextText(of: row.exercise.id, locale: locale)?.text
            == "6\u{00A0}reps · 140\u{00A0}lb")
        finished.setNext(row.id, row.plan)
        #expect(finished.nextText(of: row.exercise.id, locale: locale) == nil)
    }

    @Test("A set put right to its plan or off it: numbers set by hand stay, what was done doesn't")
    func nextAfterFix() throws {
        var finished = try finished(Workout(name: "", exercises: [bench()])) { _, _, planned in
            SetNumbers(target: planned.target, weight: Weight(145, .pounds))
        }
        let row = finished.workout.exercises[0]
        #expect(finished.differences(of: row.exercise.id, locale: locale).count == 1)
        func fix(to weight: Weight?) {
            for round in 1 ... 3 {
                finished.workoutSession = finished.workoutSession.correcting(
                    PlannedSet(row: row.id, round: round, side: nil),
                    to: SetNumbers(target: row.plan.target, weight: weight),
                )
            }
        }
        finished.adopt(row.id, true)
        fix(to: row.plan.weight)
        #expect(finished.differences(of: row.exercise.id, locale: locale).isEmpty)
        #expect(finished.next == finished.workout)

        var plan = row.plan
        plan.weight = Weight(150, .pounds)
        finished.setNext(row.id, plan)
        fix(to: Weight(145, .pounds))
        #expect(finished.differences(of: row.exercise.id, locale: locale).count == 1)
        #expect(finished.next.exercises[0].plan.weight == Weight(150, .pounds))
    }

    @Test("An exercise with no set done has no next time to set")
    func nextNotDone() throws {
        let finished = try finished(
            Workout(name: "", exercises: [bench(), pullUp()]),
            isLogged: { row, _ in row == 0 },
        )
        #expect(finished.rowsToSet(of: "pull-up").isEmpty)
    }
}
