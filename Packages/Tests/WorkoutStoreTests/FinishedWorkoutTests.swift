import Foundation
import Testing
@testable import WorkoutStore

/// What the screen after a workout reads and changes: where a finished workout differs from its
/// plan, what taking what was done makes of the plan, and how it all reads.
@Suite("A workout just finished")
struct FinishedWorkoutTests {
    private let start = Date(timeIntervalSinceReferenceDate: 800_000_000)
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

    private func bench(sets: Int = 3) throws -> WorkoutExercise {
        try .builtIn("Barbell bench press") {
            $0.sets = sets
            $0.target = .reps(8)
            $0.weight = Weight(135, .pounds)
        }
    }

    private func pullUp() throws -> WorkoutExercise {
        try .builtIn("Pull-up") {
            $0.sets = 3
            $0.target = .reps(8)
        }
    }

    private func plank() throws -> WorkoutExercise {
        try .builtIn("Plank") {
            $0.sets = 1
            $0.target = .time(seconds: 60)
        }
    }

    @Test("Done as planned: nothing differs, nothing is asked, and it says so")
    func asPlanned() throws {
        let finished = try finished(Workout(name: "Upper", exercises: [bench(), pullUp()]))
        #expect(finished.differences(locale: locale).isEmpty)
        #expect(finished.notDone.isEmpty)
        #expect(finished.next == finished.workout)
        #expect(finished.doneText(locale: locale).map(\.text).joined()
            == "2 exercises, 6 sets, all as planned")
    }

    @Test("Done over a plan then edited to match: nothing to choose, and not all as planned")
    func planEditedToMatch() throws {
        let before = try finished(Workout(name: "", exercises: [bench()])) { _, _, planned in
            SetNumbers(target: planned.target, weight: Weight(145, .pounds))
        }
        var edited = before.workout
        edited.exercises[0].plan.weight = Weight(145, .pounds)
        let finished = FinishedWorkout(workoutSession: before.workoutSession, workout: edited)
        #expect(finished.differences(locale: locale).isEmpty)
        #expect(finished.doneText(locale: locale).map(\.text).joined() == "1 exercise, 3 sets")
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
        #expect(finished.doneSets.allSatisfy { $0.isMore && $0.isLess })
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
        #expect(finished.doneText(locale: locale).map(\.text).joined() == "1 exercise, 3 sets")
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

extension FinishedWorkoutTests {
    @Test("Next time's numbers can be any, and a preset is lit only while they match it")
    func ownNumbers() throws {
        var finished = try finished(Workout(name: "", exercises: [bench()])) { _, _, _ in
            SetNumbers(target: .reps(6), weight: Weight(155, .pounds))
        }
        let row = finished.workout.exercises[0]
        #expect(finished.partsToSet(of: row.id) == [.target, .weight])
        #expect(finished.preset(of: row.id) == .planned)
        finished.adopt(row.id, true)
        #expect(finished.preset(of: row.id) == .done)

        var plan = finished.next.exercises[0].plan
        plan.weight = Weight(145, .pounds)
        finished.setNext(row.id, plan)
        #expect(finished.next.exercises[0].plan == plan)
        #expect(finished.preset(of: row.id) == nil)

        plan.weight = Weight(155, .pounds)
        finished.setNext(row.id, plan)
        #expect(finished.preset(of: row.id) == .done, "back by hand, it is lit again")
        plan.target = .reps(8)
        plan.repsBySet = SetValues(isVariable: true, values: [8, 8, 8])
        plan.weight = Weight(135, .pounds)
        finished.setNext(row.id, plan)
        #expect(finished.preset(of: row.id) == .planned)
        #expect(finished.next.exercises[0].plan.repsBySet.isVariable, "each set stays its own")

        finished.adopt(row.id, false)
        #expect(finished.next == finished.workout)
    }

    @Test("In a superset cut short, only the exercise that asks about its rounds sets them")
    func ownRounds() throws {
        var workout = try Workout(name: "", exercises: [bench(), pullUp()])
        workout.join(workout.exercises[0].id, .below)
        var finished = finished(
            workout,
            done: { row, _, planned in
                row == 0 ? SetNumbers(target: planned.target, weight: Weight(145, .pounds))
                    : SetNumbers(target: .reps(6), weight: nil)
            },
            isLogged: { _, round in round < 3 },
        )
        let rows = finished.workout.exercises
        #expect(finished.partsToSet(of: rows[0].id) == [.sets, .target, .weight])
        #expect(finished.partsToSet(of: rows[1].id) == [.target])

        var first = finished.next.exercises[0].plan
        first.sets = 4
        finished.setNext(rows[0].id, first)
        var second = finished.next.exercises[1].plan
        #expect(second.sets == 4)
        #expect(finished.preset(of: rows[1].id) == .planned, "its partner's rounds aren't its own")
        second.target = .reps(7)
        finished.setNext(rows[1].id, second)
        #expect(finished.next.exercises.map(\.plan.sets) == [4, 4])

        finished.adopt(rows[0].id, false)
        #expect(finished.next.exercises.map(\.plan.sets) == [3, 3])
        #expect(finished.next.exercises[1].plan.target == .reps(7))
    }

    @Test("A set put right after its plan took it: the plan follows")
    func correctedAfterAdopting() throws {
        var finished = try finished(Workout(name: "", exercises: [bench()])) { _, _, planned in
            SetNumbers(target: planned.target, weight: Weight(145, .pounds))
        }
        let row = finished.workout.exercises[0]
        finished.adopt(row.id, true)
        for round in 1 ... 3 {
            finished.workoutSession = finished.workoutSession.correcting(
                PlannedSet(row: row.id, round: round, side: nil),
                to: SetNumbers(target: .reps(8), weight: Weight(150, .pounds)),
            )
        }
        #expect(finished.next.exercises[0].plan.weight == Weight(150, .pounds))
    }

    @Test("The review lists each set beside its plan, and opens it")
    func review() throws {
        let finished = try finished(Workout(name: "", exercises: [bench()])) { _, round, planned in
            round == 2 ? SetNumbers(target: .reps(6), weight: planned.weight) : nil
        }
        let exercise = try #require(finished.review(locale: locale).first)
        #expect(exercise.name == "Barbell bench press")
        #expect(exercise.sets.map(\.title) == ["Set 1", "Set 2", "Set 3"])
        #expect(exercise.sets.map(\.planned) == [
            nil, "8\u{00A0}×\u{00A0}135\u{00A0}lb", nil,
        ])
        #expect(exercise.sets[1].done == "6\u{00A0}×\u{00A0}135\u{00A0}lb")
        #expect(exercise.sets[1].isLess)
        #expect(exercise.sets.allSatisfy { $0.parts == [.target, .weight] })
    }

    @Test("Its length reads in hours and minutes, and under a minute in seconds")
    func length() throws {
        let finished = try finished(Workout(name: "", exercises: [plank()]))
        #expect(finished.workoutSession.lengthFigures(locale: locale).map { [$0.number, $0.unit] }
            == [["42", "min"]])
        #expect(finished.spokenLength(locale: locale) == "42 minutes")
        func figures(_ seconds: Double) -> [[String]] {
            var workoutSession = WorkoutSession(
                workoutID: UUID(),
                workoutName: "",
                startedAt: start,
            )
            workoutSession.endedAt = start.addingTimeInterval(seconds)
            return workoutSession.lengthFigures(locale: locale).map { [$0.number, $0.unit] }
        }
        #expect(figures(48) == [["48", "sec"]])
        #expect(figures(3900) == [["1", "hr"], ["5", "min"]])
        #expect(figures(7200) == [["2", "hr"]])
        // As Log rounds it, up to a whole hour too.
        #expect(figures(42 * 60 + 40) == [["43", "min"]])
        #expect(figures(3595) == [["1", "hr"]])
    }

    @Test("Its start and finish read as times of day")
    func timesOfDay() throws {
        let finished = try finished(Workout(name: "", exercises: [plank()]))
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = try #require(TimeZone(identifier: "UTC"))
        let times = finished.workoutSession.timesOfDay(locale: locale, calendar: calendar)
        // 800,000,000 seconds past 2001 is 6:13:20 AM; the workout takes 42 minutes.
        #expect([times.start, times.finish] == ["6:13\u{202F}AM", "6:55\u{202F}AM"])
    }

    @Test("Heart rate: outside the workout left out, broken at a gap, and nil with too little")
    func heartRate() throws {
        var finished = try finished(Workout(name: "", exercises: [plank()]))
        let reading = { (second: Double, beats: Double) in
            HeartRate(beatsPerMinute: beats, at: start.addingTimeInterval(second))
        }
        finished.take([reading(10, 100), reading(15, 110)])
        #expect(finished.heartRateLine == nil)

        // Before the start and after the end, then two stretches ten minutes apart.
        finished.take(
            [reading(-5, 200), reading(42 * 60 + 5, 200)]
                + (0 ..< 10).map { reading(Double($0) * 5, 100) }
                + (0 ..< 10).map { reading(600 + Double($0) * 5, 140) },
        )
        let line = try #require(finished.heartRateLine)
        #expect(line.average == 120)
        #expect(line.highest == 140)
        #expect(line.runs.count == 2)
        #expect(line.runs[0].allSatisfy { $0.level == 0 })
        #expect(line.runs[1].allSatisfy { $0.level == 1 })
        #expect(finished.spokenLength(locale: locale)
            == "42 minutes. Heart rate: average 120, highest 140.")
    }

    @Test("Heart rate over the link: thinned to fit, and back as it was to the second and beat")
    func heartRatesOverLink() throws {
        let readings = (0 ..< 3200).map { index in
            HeartRate(beatsPerMinute: 120, at: start.addingTimeInterval(Double(index) * 5))
        }
        let sent = try #require(LinkHeartRates(readings))
        #expect(sent.readings.count <= LinkHeartRates.limit)
        #expect(sent.readings.first == readings.first)
        #expect(LinkHeartRates([]) == nil)
        let message = LinkMessage(session: UUID(), body: .heartRates(sent))
        let data = try message.encoded()
        #expect(data.count < 60000)
        #expect(LinkMessage.decoded(from: data) == message)
    }
}

extension FinishedWorkoutTests {
    @Test("In the app's other unit, every weight reads in it, sets logged in either compared")
    func otherUnit() throws {
        let stored = try bench()
        let row = WorkoutExercise(
            id: stored.id,
            exercise: stored.exercise.weighed(in: .kilograms),
            plan: stored.plan,
        )
        var finished = finished(Workout(name: "", exercises: [row])) { _, round, planned in
            // The first as planned, in pounds; the rest after the unit was changed.
            round == 1 ? nil : SetNumbers(target: planned.target, weight: Weight(65, .kilograms))
        }
        let difference = try #require(finished.differences(locale: locale).first)
        let part = try #require(difference.parts.first)
        #expect(part.planned == "61.2\u{00A0}kg")
        #expect(part.done.map(\.text) == ["61.2", "65", "65"])
        #expect(part.done.map(\.against) == [.same, .more, .more])
        let sets = finished.review(locale: locale)[0].sets
        #expect(sets.allSatisfy { !$0.done.contains("lb") && $0.planned?.contains("lb") != true })

        finished.adopt(difference.id, true)
        let next = finished.next.exercises[0]
        #expect(next.plan.weight?.unit == .kilograms)
        #expect(next.plannedNumbers(round: 1).hasSameWeight(as: row.plannedNumbers(round: 1)))
        #expect(next.plannedNumbers(round: 2).weight == Weight(65, .kilograms))
    }
}
