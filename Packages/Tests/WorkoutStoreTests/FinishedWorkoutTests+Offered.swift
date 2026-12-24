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
}
