import Foundation
import Testing
@testable import WorkoutStore

/// What the page after a workout reads: which rows it lists, and each exercise's sets.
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

    @Test("Done exercise by exercise, a set left out or not, it lists the workout's own rows")
    func keepsRows() throws {
        let workout = try Workout(name: "Upper", exercises: [bench(), pullUp(), plank()])
        #expect(finished(workout).keepsRows(in: .builtIn))
        #expect(finished(workout, isLogged: { $0 != 0 || $1 < 3 }).keepsRows(in: .builtIn))
    }

    @Test("It doesn't with an exercise left out, or one done in two rows, as Log lists it once")
    func losesRows() throws {
        let workout = try Workout(name: "Upper", exercises: [bench(), pullUp(), plank()])
        #expect(!finished(workout, isLogged: { row, _ in row != 1 }).keepsRows(in: .builtIn))
        #expect(!finished(workout, isLogged: { row, _ in row != 2 }).keepsRows(in: .builtIn))
        let twice = try Workout(name: "", exercises: [pullUp(), plank(), pullUp()])
        #expect(!finished(twice).keepsRows(in: .builtIn))
    }

    @Test("An exercise's sets each read what was done, and open")
    func sets() throws {
        let finished = try finished(Workout(name: "", exercises: [bench()])) { _, round, planned in
            round == 2 ? SetNumbers(target: .reps(6), weight: planned.weight) : nil
        }
        let exercise = try #require(finished.workoutSession.loggedExercises(in: .builtIn).first)
        let sets = exercise.sets(locale: locale)
        #expect(sets.map(\.title) == ["Set 1", "Set 2", "Set 3"])
        #expect(sets[1].spoken == "Set 2, 6 reps at 135 pounds")
        #expect(sets[1].label.full == "6×135")
        #expect(sets.allSatisfy { $0.editable.map(\.parts) == [[.target, .weight]] })
    }

    @Test("In the app's other unit, every set reads in it, those logged in either")
    func otherUnit() throws {
        let finished = try finished(Workout(name: "", exercises: [bench()])) { _, round, planned in
            round == 1 ? nil : SetNumbers(target: planned.target, weight: Weight(65, .kilograms))
        }
        let sets = try #require(
            finished.workoutSession.loggedExercises(in: DistanceTests.list(.kilograms)).first,
        )
        .sets(locale: locale)
        #expect(sets.allSatisfy { !$0.spoken.contains("pound") })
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
