import Foundation
import Testing
@testable import WorkoutStore

/// What the screen after a workout offers for next time, and what it leaves out.
extension FinishedWorkoutTests {
    private func planks(_ sets: Int) throws -> Workout {
        try Workout(name: "", exercises: [.builtIn("Plank") {
            $0.sets = sets
            $0.target = .time(seconds: 60)
        }])
    }

    @Test("A timed set logged at 0 seconds leaves its round as planned next time")
    func loggedAtZero() throws {
        var finished = try finished(planks(2)) { _, round, _ in
            SetNumbers(target: .time(seconds: round == 1 ? 0 : 45), weight: nil)
        }
        let difference = try #require(finished.differences(locale: locale).first)
        #expect(difference.parts.first?.done.map(\.text) == ["0:00", "0:45"])
        finished.adopt(difference.id, true)
        let next = finished.next.exercises[0]
        #expect(next.plannedNumbers(round: 1).target == .time(seconds: 60))
        #expect(next.plannedNumbers(round: 2).target == .time(seconds: 45))
    }

    @Test("A timed set still counting as the workout is finished isn't offered for next time")
    func cutShortByFinish() throws {
        let workout = try planks(1)
        let start = Date(timeIntervalSinceReferenceDate: 800_000_000)
        let set = try #require(workout.setOrder.first)
        let logged = WorkoutSession(
            workoutID: workout.id,
            workoutName: "",
            startedAt: start,
        ).logging(
            set,
            of: workout.exercises[0],
            done: SetNumbers(target: .time(seconds: 12), weight: nil),
            at: start.addingTimeInterval(12),
        )
        let cut = FinishedWorkout(
            workoutSession: logged.finishing(at: start.addingTimeInterval(12)),
            workout: workout,
        )
        #expect(cut.differences(locale: locale).isEmpty)
        let early = FinishedWorkout(
            workoutSession: logged.finishing(at: start.addingTimeInterval(20)),
            workout: workout,
        )
        #expect(early.differences(locale: locale).first?.parts.first?.doneText == "0:12")
    }

    @Test("A superset done for fewer rounds says rounds")
    func fewerRounds() throws {
        var workout = try Workout(name: "", exercises: [
            .builtIn("Pull-up") { $0.sets = 3 },
            .builtIn("Push-up") { $0.sets = 3 },
        ])
        workout.join(workout.exercises[0].id, .below)
        let finished = finished(workout, isLogged: { _, round in round < 3 })
        let part = try #require(finished.differences(locale: locale).first?.parts.first)
        #expect(part.planned == "3\u{00A0}rounds")
        #expect(part.doneText == "2\u{00A0}rounds")
    }

    @Test("A set is marked against the plan shown beside it, one edited after the set included")
    func againstThePlanShown() throws {
        let workout = try Workout(name: "", exercises: [.builtIn("Pull-up") {
            $0.sets = 2
            $0.target = .reps(10)
        }])
        let before = finished(workout) { _, round, _ in
            SetNumbers(target: .reps(round == 1 ? 12 : 15), weight: nil)
        }
        var edited = workout
        edited.exercises[0].plan.target = .reps(15)
        let finished = FinishedWorkout(workoutSession: before.workoutSession, workout: edited)
        let part = try #require(finished.differences(locale: locale).first?.parts.first)
        #expect(part.planned == "15\u{00A0}reps")
        #expect(part.done.map(\.against) == [.less, .same])
    }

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

    @Test("An exercise's sets each read beside their plan, and open")
    func sets() throws {
        let finished = try finished(Workout(name: "", exercises: [bench()])) { _, round, planned in
            round == 2 ? SetNumbers(target: .reps(6), weight: planned.weight) : nil
        }
        let exercise = try #require(finished.workoutSession.loggedExercises(in: .builtIn).first)
        let sets = exercise.sets(locale: locale)
        #expect(sets.map(\.title) == ["Set 1", "Set 2", "Set 3"])
        #expect(sets.map(\.isLess) == [false, true, false])
        #expect(sets[1].spoken
            == "Set 2, 6 reps at 135 pounds, planned 8 reps at 135 pounds")
        #expect(sets[1].done == "6\u{00A0}×\u{00A0}135\u{00A0}lb")
        #expect(sets.allSatisfy { $0.editable.map(\.parts) == [[.target, .weight]] })
    }

    @Test("Its length is one figure: minutes, hours and minutes, or under a minute seconds")
    func length() throws {
        let finished = try finished(Workout(name: "", exercises: [plank()]))
        #expect(finished.workoutSession.spokenLength(locale: locale) == "42 minutes")
        func figure(_ seconds: Double) -> [String] {
            var workoutSession = WorkoutSession(
                workoutID: UUID(),
                workoutName: "",
                startedAt: start,
            )
            workoutSession.endedAt = start.addingTimeInterval(seconds)
            let figure = workoutSession.lengthFigure(locale: locale)
            return [figure.number, figure.unit]
        }
        #expect(figure(42 * 60) == ["42", "minutes"])
        #expect(figure(48) == ["48", "seconds"])
        #expect(figure(60) == ["1", "minute"])
        #expect(figure(3900) == ["1:05", "hours"])
        #expect(figure(7200) == ["2:00", "hours"])
        // As Log rounds it, up to a whole hour too.
        #expect(figure(42 * 60 + 40) == ["43", "minutes"])
        #expect(figure(3595) == ["1:00", "hours"])
    }

    @Test("When it was reads as its day and its two times, the first without its half of the day")
    func when() throws {
        var workoutSession = try finished(Workout(name: "", exercises: [plank()])).workoutSession
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = try #require(TimeZone(identifier: "UTC"))
        // 800,000,000 seconds past 2001 is 6:13:20 AM; the workout takes 42 minutes.
        func text(isSpoken: Bool = false, _ locale: Locale? = nil) -> String {
            workoutSession.whenText(
                isSpoken: isSpoken,
                locale: locale ?? self.locale,
                calendar: calendar,
            )
            .replacing("\u{202F}", with: " ")
        }
        #expect(text() == "Sat, May 9 · 6:13 to 6:55 AM")
        #expect(text(isSpoken: true) == "Saturday, May 9, 6:13 to 6:55 AM")
        #expect(text(Locale(identifier: "en_GB")).hasSuffix("06:13 to 06:55"))
        workoutSession.endedAt = start.addingTimeInterval(6 * 3600)
        #expect(text() == "Sat, May 9 · 6:13 AM to 12:13 PM")
        // Past midnight, each with its half of the day and neither with a date.
        workoutSession.endedAt = start.addingTimeInterval(18 * 3600)
        #expect(text() == "Sat, May 9 · 6:13 AM to 12:13 AM")
    }

    @Test("Heart rate: outside the workout left out, broken at a gap, and nil with too little")
    func heartRate() throws {
        let finished = try finished(Workout(name: "", exercises: [plank()]))
        let reading = { (second: Double, beats: Double) in
            HeartRate(beatsPerMinute: beats, at: start.addingTimeInterval(second))
        }
        let few = [reading(10, 100), reading(15, 110)]
        #expect(HeartRateReadings(few, of: finished.workoutSession).line == nil)

        // Before the start and after the end, then two stretches ten minutes apart.
        let heartRate = HeartRateReadings(
            [reading(-5, 200), reading(42 * 60 + 5, 200)]
                + (0 ..< 10).map { reading(Double($0) * 5, 100) }
                + (0 ..< 10).map { reading(600 + Double($0) * 5, 140) },
            of: finished.workoutSession,
        )
        let line = try #require(heartRate.line)
        #expect(heartRate.summary?.figures(locale: locale) == ["low 100", "avg 120", "high 140"])
        #expect(line.runs.count == 2)
        #expect(line.runs[0].allSatisfy { $0.level == 0 })
        #expect(line.runs[1].allSatisfy { $0.level == 1 })
        #expect(finished.workoutSession.spokenFigures(locale: locale) == "42 minutes, 1 set")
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
        let sets = try #require(
            finished.workoutSession.loggedExercises(in: DistanceTests.list(.kilograms)).first,
        )
        .sets(locale: locale)
        #expect(sets.allSatisfy { !$0.done.contains("lb") && !$0.spoken.contains("pound") })

        finished.adopt(difference.id, true)
        let next = finished.next.exercises[0]
        #expect(next.plan.weight?.unit == .kilograms)
        #expect(next.plannedNumbers(round: 1).hasSameWeight(as: row.plannedNumbers(round: 1)))
        #expect(next.plannedNumbers(round: 2).weight == Weight(65, .kilograms))
    }
}
