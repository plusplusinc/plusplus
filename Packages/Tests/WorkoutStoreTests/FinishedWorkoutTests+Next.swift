import Foundation
import Testing
@testable import WorkoutStore

/// Next time's numbers, for any exercise done, and the line that says them.
extension FinishedWorkoutTests {
    @Test("One done as planned can ask for more next time, and keeps it")
    func nextOnPlan() throws {
        var finished = try finished(Workout(name: "", exercises: [bench(), pullUp()]))
        let row = finished.workout.exercises[0]
        #expect(finished.partsToSet(of: row.id) == [.sets, .target, .weight])
        #expect(finished.nextText(of: row.id, locale: locale) == nil)

        var plan = row.plan
        plan.weight = Weight(140, .pounds)
        finished.setNext(row.id, plan)
        #expect(finished.next.exercises[0].plan == plan)
        #expect(finished.next.exercises[1] == finished.workout.exercises[1])
        #expect(finished.differences(locale: locale).isEmpty, "what was done is as it was")
        let text = finished.nextText(of: row.id, locale: locale)
        #expect(text == .init(text: "140\u{00A0}lb", spoken: "140 pounds"))

        plan.target = .reps(6)
        finished.setNext(row.id, plan)
        #expect(finished.nextText(of: row.id, locale: locale)?.text
            == "6\u{00A0}reps · 140\u{00A0}lb")
        finished.setNext(row.id, row.plan)
        #expect(finished.nextText(of: row.id, locale: locale) == nil)
    }

    @Test("A set put right to its plan or off it: numbers set by hand stay, what was done doesn't")
    func nextAfterFix() throws {
        var finished = try finished(Workout(name: "", exercises: [bench()])) { _, _, planned in
            SetNumbers(target: planned.target, weight: Weight(145, .pounds))
        }
        let row = finished.workout.exercises[0]
        #expect(finished.differences(locale: locale).count == 1)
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
        #expect(finished.differences(locale: locale).isEmpty)
        #expect(finished.next == finished.workout)

        var plan = row.plan
        plan.weight = Weight(150, .pounds)
        finished.setNext(row.id, plan)
        fix(to: Weight(145, .pounds))
        #expect(finished.differences(locale: locale).count == 1)
        #expect(finished.next.exercises[0].plan.weight == Weight(150, .pounds))
    }

    @Test("What was done takes the place of numbers set by hand, and Undo brings those back")
    func undo() throws {
        var finished = try finished(Workout(name: "", exercises: [bench()])) { _, _, planned in
            SetNumbers(target: planned.target, weight: Weight(145, .pounds))
        }
        let row = finished.workout.exercises[0]
        var plan = row.plan
        plan.weight = Weight(140, .pounds)
        finished.setNext(row.id, plan)
        finished.adopt(row.id, true)
        #expect(finished.takesDone(row.id))
        #expect(finished.next.exercises[0].plan.weight == Weight(145, .pounds))
        finished.adopt(row.id, false)
        #expect(finished.next.exercises[0].plan.weight == Weight(140, .pounds))

        finished.adopt(row.id, true)
        plan.weight = Weight(150, .pounds)
        finished.setNext(row.id, plan)
        #expect(!finished.takesDone(row.id), "a step after it leaves nothing to undo")
    }

    @Test(
        "Large figures say what each was once changed",
    )
    func figures() throws {
        var finished = try finished(Workout(name: "", exercises: [bench()])) { _, round, _ in
            SetNumbers(target: .reps(round == 1 ? 10 : 6), weight: Weight(135, .pounds))
        }
        let row = finished.workout.exercises[0]
        func read() -> [String] {
            finished.nextFigures(of: row.id, locale: locale).map {
                [$0.number, $0.unit, $0.was].compactMap(\.self).joined(separator: " ")
                    .replacing("\u{00A0}", with: " ")
            }
        }
        #expect(read() == ["8 reps", "135 lb"])
        #expect(finished.nextSets(of: row.id, locale: locale) == "3 sets", "as many as planned")
        finished.adopt(row.id, true)
        #expect(read() == ["6–10 10, 6, 6 reps", "135 lb"])

        var next = finished.next.exercises[0]
        next.stepEverySet(.target, by: .up)
        next.stepEverySet(.weight, by: .up)
        finished.setNext(row.id, next.plan)
        #expect(read() == ["7–11 11, 7, 7 reps", "140 lb was 135"])
        #expect((1 ... 3).map { next.plannedNumbers(round: $0).target }
            == [.reps(11), .reps(7), .reps(7)])
    }

    @Test("Sets that vary are listed in order, as planned and as changed")
    func variedFigures() throws {
        var row = try bench()
        row.plan.repsBySet = SetValues(isVariable: true, values: [10, 8, 6])
        for (done, reads) in [
            ([12, 8, 8], "8–12 12, 8, 8 reps"),
            ([6, 8, 10], "6–10 6, 8, 10 reps"),
        ] {
            var finished = finished(Workout(name: "", exercises: [row])) { _, round, _ in
                SetNumbers(target: .reps(done[round - 1]), weight: Weight(135, .pounds))
            }
            func read() throws -> String {
                let figure = try #require(finished.nextFigures(of: row.id, locale: locale).first)
                return [figure.number, figure.unit, figure.was].compactMap(\.self)
                    .joined(separator: " ").replacing("\u{00A0}", with: " ")
            }
            #expect(try read() == "6–10 10, 8, 6 reps")
            finished.adopt(row.id, true)
            #expect(try read() == reads)
        }
    }

    @Test("More sets than are listed read as their range alone")
    func manySets() throws {
        let finished = try finished(Workout(name: "", exercises: [bench(sets: 7)])) { _, round, _ in
            SetNumbers(target: .reps(round), weight: Weight(135, .pounds))
        }
        var next = finished
        let row = finished.workout.exercises[0].id
        next.adopt(row, true)
        let figure = try #require(next.nextFigures(of: row, locale: locale).first)
        #expect(figure.number == "1–7")
        #expect(figure.unit == "reps")
    }

    @Test("A time from under a minute to over reads on a clock, and what it was with its unit")
    func timeFigures() throws {
        var finished = try finished(Workout(name: "", exercises: [.builtIn("Plank") {
            $0.sets = 2
            $0.target = .time(seconds: 45)
        }])) { _, round, _ in
            SetNumbers(target: .time(seconds: round == 1 ? 90 : 45), weight: nil)
        }
        let row = finished.workout.exercises[0]
        finished.adopt(row.id, true)
        let varied = try #require(finished.nextFigures(of: row.id, locale: locale).first)
        #expect(varied.number == "0:45–1:30")
        #expect(varied.unit == "1m\u{00A0}30s, 45s")
        #expect(varied.was == nil, "Each set's time, not what they were")

        var plan = row.plan
        plan.target = .time(seconds: 90)
        finished.setNext(row.id, plan)
        let alike = try #require(finished.nextFigures(of: row.id, locale: locale).first)
        #expect(alike.number == "1:30")
        #expect(alike.unit == "min")
        #expect(alike.was == "was 45 seconds")
    }

    @Test("Sets that vary stop together, so none runs into the next")
    func stepsTogether() throws {
        var row = try bench(sets: 2)
        row.plan.repsBySet = SetValues(isVariable: true, values: [1, 4])
        #expect(!row.canStepEverySet(.target, by: .down))
        row.stepEverySet(.target, by: .down)
        #expect(row.plan.repsBySet.values == [1, 4])
        #expect(row.canStepEverySet(.target, by: .up))
    }
}
