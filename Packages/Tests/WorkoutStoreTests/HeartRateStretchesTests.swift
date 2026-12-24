import Foundation
import Testing
@testable import WorkoutStore

@Suite("A finished workout's heart rate, by set and by exercise")
struct HeartRateStretchesTests {
    private let start = Date(timeIntervalSinceReferenceDate: 800_000_000)
    private let locale = Locale(identifier: "en_US")

    @Test("A set owns the time from the one before it, moved on by a third of the gap to the next")
    func gaps() {
        let stretches = HeartRateStretches.of(
            [("a", 60), ("b", 120), ("c", 300)],
            length: 330,
        )
        // A third of 60 is 20; a third of 180 is past the most, 30; the last goes on to the end.
        #expect(stretches["a"] == [0 ... 80])
        #expect(stretches["b"] == [80 ... 150])
        #expect(stretches["c"] == [150 ... 330])
    }

    @Test("Sets in a row of one exercise join up; a superset's take turns")
    func joined() {
        let stretches = HeartRateStretches.of(
            [("a", 30), ("a", 60), ("b", 90), ("c", 120), ("b", 150), ("c", 180)],
            length: 400,
        )
        #expect(stretches["a"] == [0 ... 70])
        #expect(stretches["b"] == [70 ... 100, 130 ... 160])
        // The rest of the workout after the last set's lag is no one's.
        #expect(stretches["c"] == [100 ... 130, 160 ... 210])
    }

    @Test("Nothing logged, one set, and sets logged at one moment")
    func edges() {
        #expect(HeartRateStretches.of([], length: 60).isEmpty)
        #expect(HeartRateStretches.of([("a", 10)], length: 20) == ["a": [0 ... 20]])
        let together = HeartRateStretches.of([("a", 10), ("b", 10)], length: 20)
        #expect(together == ["a": [0 ... 10], "b": [10 ... 20]])
    }

    /// Bench then pull-ups, three sets each a minute apart, at 100 then 150 beats.
    private func finished(gap: ClosedRange<Double>? = nil) throws -> FinishedWorkout {
        let rows = try [
            WorkoutExercise.builtIn("Barbell bench press") { $0.sets = 3 },
            .builtIn("Pull-up") { $0.sets = 3 },
        ]
        let workout = Workout(name: "", exercises: rows)
        var session = WorkoutSession(workoutID: workout.id, workoutName: "", startedAt: start)
        for (index, set) in workout.setOrder.enumerated() {
            let row = try #require(rows.first { $0.id == set.row })
            session = session.logging(
                set,
                of: row,
                done: nil,
                at: start.addingTimeInterval(Double(index + 1) * 60),
            )
        }
        var finished = FinishedWorkout(
            workoutSession: session.finishing(at: start.addingTimeInterval(400)),
            workout: workout,
        )
        finished.take(stride(from: 0.0, to: 400, by: 5).compactMap { second in
            gap?.contains(second) == true ? nil : HeartRate(
                beatsPerMinute: second <= 200 ? 100 : 150,
                at: start.addingTimeInterval(second),
            )
        })
        return finished
    }

    @Test("An exercise's average and highest are over its own stretches")
    func exercises() throws {
        let beats = try finished().exerciseHeartRates()
        let bench = try #require(beats["barbell-bench-press"])
        #expect(bench.average == 100)
        #expect(bench.highest == 100)
        #expect(bench.stretches == [0 ... 0.5])
        let pullUp = try #require(beats["pull-up"])
        #expect(pullUp.average == 150)
        #expect(pullUp.detail(locale: locale) == "avg 150 · high 150 bpm")
    }

    @Test("Each set is on the line where it was logged, with its words and beats")
    func sets() throws {
        let finished = try finished()
        let line = try #require(finished.heartRateLine)
        #expect(line.detail(locale: locale) == "high 150 bpm")
        #expect(line.marks.map(\.beats) == [100, 120, 140])
        let sets = finished.heartRateSets(
            of: finished.workoutSession.loggedExercises(in: .builtIn),
            on: line,
            locale: locale,
        )
        #expect(sets.map(\.place) == [1, 2, 3, 1, 2, 3].map { "Set \($0) of 3" })
        #expect(sets.map(\.beats) == [100, 100, 100, 150, 150, 150])
        #expect(abs(sets[0].at - 60.0 / 400) < 0.001)
        #expect(sets[0].name == "Barbell bench press")
        #expect(sets[3].detail(locale: locale) == "Set 1 of 3 · 150 bpm")
        #expect(sets[3].spoken(locale: locale)
            .hasPrefix("Pull-up, set 1 of 3, 6 reps, 150 beats per minute"))
    }

    @Test("A set logged while the Watch read nothing has no place on the line")
    func brokenLine() throws {
        // Out from the first minute to past the third set.
        let finished = try finished(gap: 65 ... 220)
        let line = try #require(finished.heartRateLine)
        #expect(line.runs.count == 2)
        let sets = finished.heartRateSets(
            of: finished.workoutSession.loggedExercises(in: .builtIn),
            on: line,
            locale: locale,
        )
        #expect(sets.map(\.place)
            == ["Set 1 of 3", "Set 1 of 3", "Set 2 of 3", "Set 3 of 3"])
    }

    @Test("Readings through a pause are left out, and the line picks up where it stopped")
    func paused() throws {
        let pause = DateInterval(start: start.addingTimeInterval(100), duration: 120)
        let session = WorkoutSession(
            workoutID: UUID(),
            workoutName: "",
            startedAt: start,
            pausedSeconds: pause.duration,
            pauses: [pause],
        )
        var finished = FinishedWorkout(
            workoutSession: session.finishing(at: start.addingTimeInterval(320)),
            workout: Workout(),
        )
        finished.take(stride(from: 0.0, through: 320, by: 5).map { second in
            let date = start.addingTimeInterval(second)
            let isPaused = pause.start < date && date < pause.end
            return HeartRate(beatsPerMinute: isPaused ? 60 : 120, at: date)
        })
        let line = try #require(finished.heartRateLine)
        #expect(line.average == 120)
        #expect(line.highest == 120)
        #expect(line.runs.count == 2)
        #expect(line.runs[0].last?.at == 0.5)
        #expect(line.runs[1].first?.at == 0.5)
    }
}
