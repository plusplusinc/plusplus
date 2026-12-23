import Foundation
import Testing
@testable import WorkoutStore

/// A workout whose sets are planned to differ, wherever a set's numbers are read: each set comes
/// up and logs at its own, on the phone, the Watch, and the Lock Screen.
@Suite("Sets planned to differ")
struct SetsDifferTests {
    private static let locale = Locale(identifier: "en_US")

    private static func live() throws -> LiveWorkout {
        try SetNumbersTests.live(Workout(exercises: [SetValuesTests.varied()]))
    }

    private static func numbers(_ reps: Int, _ pounds: Double) -> SetNumbers {
        SetNumbers(target: .reps(reps), weight: Weight(pounds, .pounds))
    }

    /// `live` with its first set logged at its plan.
    private static func afterFirst(_ live: LiveWorkout) throws -> LiveWorkout {
        try #require(live.handling(
            .did(.log(SetNumbersTests.set(live, round: 1))),
            at: SetNumbersTests.at(10),
        ))
    }

    @Test("Each set logs at its own numbers, planned at them, and its line's labels read them")
    func logs() throws {
        var live = try Self.live()
        let row = live.workout.exercises[0].id
        #expect(live.line(of: row).map { $0.numbers.lineLabel(locale: Self.locale).full }
            == ["12×30", "10×35", "8×40"])
        for round in 1 ... 3 {
            live = try #require(live.handling(
                .did(.log(SetNumbersTests.set(live, round: round))),
                at: SetNumbersTests.at(Double(round) * 200),
            ))
        }
        let expected = [Self.numbers(12, 30), Self.numbers(10, 35), Self.numbers(8, 40)]
        #expect(live.workoutSession.sets.map(\.numbers) == expected)
        #expect(live.workoutSession.sets.map(\.plannedNumbers) == expected)
    }

    @Test("A set's own change today is over its own plan, and its other value follows that plan")
    func ownNumbersOverItsPlan() throws {
        let live = try Self.afterFirst(Self.live())
        let second = SetNumbersTests.set(live, round: 2)
        let held = try #require(live.handling(
            .did(.change(second, to: Self.numbers(9, 35))),
            at: SetNumbersTests.at(20),
        ))
        #expect(held.workoutSession.ownNumbers == SetOwnNumbers(set: second, target: .reps(9)))

        var edited = held.workout
        edited.exercises[0].step(.target, round: 1, by: .up)
        edited.exercises[0].step(.target, round: 2, by: .up)
        edited.exercises[0].step(.weight, round: 2, by: .up)
        edited.exercises[0].step(.weight, round: 3, by: .up)
        let after = try #require(held.handling(.edited(edited), at: SetNumbersTests.at(30)))
        // Logged, as done; this one, its own reps and the plan's new weight; to come, the plan's.
        #expect(after.line(of: second.row).map(\.numbers)
            == [Self.numbers(12, 30), Self.numbers(9, 40), Self.numbers(8, 45)])
        #expect(after.workoutSession.sets.first?.plannedNumbers == Self.numbers(12, 30))
    }

    @Test("A timed set's count, and the time it logs, are its own")
    func timed() throws {
        let plank = try WorkoutExercise.builtIn("Plank") {
            $0.secondsBySet = SetValues(isVariable: true, values: [20, 40, 30])
            $0.rest = .byHand(seconds: 0)
        }
        let live = TimedSetTests.started(Workout(exercises: [plank]))
        #expect(live.timedSet?.length == 20)
        let logged = try TimedSetTests.logged(live, at: 30)
        #expect(logged.workoutSession.sets.first?.numbers.target == .time(seconds: 20))
        var second = logged
        second.workoutSession = logged.beginningCount(at: TimedSetTests.at(31))
        #expect(second.timedSet?.length == 40)
    }

    @Test("The Watch and the Lock Screen come up at the set's numbers")
    func watchAndLockScreen() throws {
        let workout = try Workout(exercises: [WorkoutExercise.builtIn("Goblet squat") {
            $0.repsBySet = SetValues(isVariable: true, values: [12, 10, 8])
            $0.weightBySet = SetValues(isVariable: true, values: [30, 35, 40])
            $0.rest = .byHand(seconds: 30)
        }])
        let (live, now) = WatchFixture.run(workout, sets: 1, then: 40)
        let face = try #require(live.watchFace(at: now, locale: Self.locale))
        #expect(face.middle == .figures([
            PlanFigure(number: "10", unit: "reps"),
            PlanFigure(number: "35", unit: "lb"),
        ]))
        let state = try WorkoutActivityTests.state(live, at: now)
        #expect(WorkoutActivityTests.figures(state) == ["10|reps", "35|lb"])
    }

    @Test("Each set crosses to the Watch and logs there as the phone would")
    func crossesTheLink() throws {
        let live = try Self.live()
        let message = LinkMessage(
            session: live.workoutSession.id,
            body: .state(LinkedWorkoutTests.state(live, rev: 1)),
        )
        let read = try #require(try LinkMessage.decoded(from: message.encoded()))
        guard case let .state(state) = read.body else {
            Issue.record("Expected a state")
            return
        }
        var linked = LinkedWorkout()
        linked.take(state, for: live.workoutSession.id)
        let wrist = try #require(linked.live)
        #expect(wrist.line(of: live.workout.exercises[0].id)
            == live.line(of: live.workout.exercises[0].id))
        #expect(wrist.watchList(locale: Self.locale) == live.watchList(locale: Self.locale))

        var constant = try WorkoutExercise.builtIn("Goblet squat")
        constant.plan.repsBySet.values = [12, 10, 8]
        let row = try #require(WirePlan(Workout(exercises: [constant])).rows.first)
        #expect(row.setTargets == nil && row.setWeights == nil, "Constant, only the one number")
    }

    @Test("A workout's length counts each set's own reps or time")
    func length() throws {
        let rows = try [
            WorkoutExercise.builtIn("Push-up") {
                $0.repsBySet = SetValues(isVariable: true, values: [20, 10, 5])
                $0.rest = .byHand(seconds: 0)
            },
            WorkoutExercise.builtIn("Plank") {
                $0.secondsBySet = SetValues(isVariable: true, values: [60, 30, 15])
                $0.rest = .byHand(seconds: 0)
            },
        ]
        #expect(Workout(exercises: rows).estimatedSeconds
            == 35 * WorkoutSummary.secondsPerRep + 105 + 2 * LiveWorkout.startIn)
    }
}
