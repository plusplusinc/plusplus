import Foundation
import Testing
@testable import WorkoutStore

@Suite("How much of a finished workout its chart draws for an exercise")
struct HeartRateWindowTests {
    private let start = Date(timeIntervalSinceReferenceDate: 800_000_000)
    private let plan: Workout

    init() throws {
        // Two sets of each, with no rests, so each set takes all the time since the last.
        plan = try Workout(name: "", exercises: ["Pull-up", "Push-up", "Plank"].map { name in
            try .builtIn(name) {
                $0.sets = 2
                $0.rest = .byHand(seconds: 0)
            }
        })
    }

    /// The window on the `row`th exercise, with its sets, as (row, seconds in), over `length`
    /// seconds, in minutes.
    private func window(
        on row: Int,
        _ sets: [(row: Int, at: Double)],
        of workout: Workout? = nil,
        length: Double = 3600,
    ) throws -> [Double] {
        let workout = workout ?? plan
        var session = WorkoutSession(workoutID: workout.id, workoutName: "", startedAt: start)
        for set in sets {
            let exercise = workout.exercises[set.row]
            let next = try #require(workout.setOrder.first { planned in
                planned.row == exercise.id && !session.sets.contains { $0.planned == planned }
            })
            session = session.logging(next, of: exercise, at: start.addingTimeInterval(set.at))
        }
        let finished = FinishedWorkout(
            workoutSession: session.finishing(at: start.addingTimeInterval(length)),
            workout: workout,
        )
        let items = finished.items(in: .builtIn)
        let readings = HeartRateReadings([], of: finished.workoutSession)
        let spans = readings.spans(
            of: finished.workoutSession.loggedExercises(in: .builtIn),
            in: workout,
        )
        let window = readings.window(on: items[row].id, of: items, spans: spans)
        return [window.lowerBound, window.upperBound].map { ($0 * length / 6).rounded() / 10 }
    }

    @Test("It is the exercise's stretch and a little of what is on each side")
    func room() throws {
        // From 10 to 20 minutes in, and 15% of those ten on each side.
        #expect(try window(on: 1, [(0, 600), (1, 900), (1, 1200), (2, 1500)]) == [8.5, 21.5])
    }

    @Test("At the workout's start or end it goes no further, and is as wide")
    func ends() throws {
        #expect(try window(on: 0, [(0, 300), (0, 600), (1, 900)]) == [0, 13])
        let last = [(0, 3000), (1, 3300), (1, 3600)].map { (row: $0.0, at: Double($0.1)) }
        #expect(try window(on: 1, last) == [47, 60])
    }

    @Test("It is at least a minute, the exercise in its middle")
    func least() throws {
        #expect(try window(on: 1, [(0, 600), (1, 620), (2, 900)]) == [9.7, 10.7])
    }

    @Test("Any of a superset has all of it")
    func superset() throws {
        var workout = plan
        workout.join(workout.exercises[0].id, .below)
        let sets = [(0, 300), (1, 600), (0, 900), (1, 1200), (2, 1500)]
            .map { (row: $0.0, at: Double($0.1)) }
        #expect(try window(on: 0, sets, of: workout) == [0, 26])
        #expect(try window(on: 1, sets, of: workout) == [0, 26])
    }

    @Test("One gone back to has both its times, or where that is most of the workout, all of it")
    func wentBack() throws {
        #expect(try window(on: 1, [(0, 600), (1, 900), (0, 1200), (1, 1500)]) == [7.8, 27.3])
        #expect(try window(on: 1, [(0, 300), (1, 600), (0, 3000), (1, 3300)]) == [0, 60])
    }

    @Test("The only exercise has all of the workout, and so has a workout under a minute")
    func whole() throws {
        #expect(try window(on: 0, [(0, 1500), (0, 3500)]) == [0, 60])
        #expect(try window(on: 0, [(0, 20), (1, 30)], length: 40) == [0, 0.7])
    }

    @Test("Where it is in the workout reads as the workout's clock does")
    func time() {
        let session = WorkoutSession(workoutID: UUID(), workoutName: "", startedAt: start)
            .finishing(at: start.addingTimeInterval(3630.7))
        let readings = HeartRateReadings([], of: session)
        let locale = Locale(identifier: "en_US")
        #expect([0, 0.5, 1].map { readings.timeText(at: $0, locale: locale) }
            == ["00:00", "30:15", "1:00:30"])
    }
}
