import Foundation
import Testing
@testable import WorkoutStore

@Suite("A finished workout's heart rate, by set")
struct HeartRateSetsTests {
    private let start = Date(timeIntervalSinceReferenceDate: 800_000_000)
    private let locale = Locale(identifier: "en_US")

    /// Bench then pull-ups, three sets each a minute apart, at 100 then 150 beats.
    private func finished(
        gap: ClosedRange<Double>? = nil,
    ) throws -> (heartRate: HeartRateReadings, exercises: [LoggedExercise]) {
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
        let readings = stride(from: 0.0, to: 400, by: 5).compactMap { second in
            gap?.contains(second) == true ? nil : HeartRate(
                beatsPerMinute: second <= 200 ? 100 : 150,
                at: start.addingTimeInterval(second),
            )
        }
        return (
            HeartRateReadings(
                readings,
                of: session.finishing(at: start.addingTimeInterval(400)),
            ),
            session.loggedExercises(in: .builtIn),
        )
    }

    @Test("Each set is on the line where it was logged, with its words and beats")
    func sets() throws {
        let (heartRate, exercises) = try finished()
        let line = try #require(heartRate.line)
        #expect(line.marks.map(\.beats) == [100, 120, 140])
        let sets = heartRate.sets(of: exercises, on: line, locale: locale)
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
        let (heartRate, exercises) = try finished(gap: 65 ... 220)
        let line = try #require(heartRate.line)
        #expect(line.runs.count == 2)
        let sets = heartRate.sets(of: exercises, on: line, locale: locale)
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
        let readings = stride(from: 0.0, through: 320, by: 5).map { second in
            let date = start.addingTimeInterval(second)
            let isPaused = pause.start < date && date < pause.end
            return HeartRate(beatsPerMinute: isPaused ? 60 : 120, at: date)
        }
        let heartRate = HeartRateReadings(
            readings,
            of: session.finishing(at: start.addingTimeInterval(320)),
        )
        let line = try #require(heartRate.line)
        #expect(heartRate.summary?.figures(locale: locale) == ["low 120", "avg 120", "high 120"])
        #expect(line.runs.count == 2)
        #expect(line.runs[0].last?.at == 0.5)
        #expect(line.runs[1].first?.at == 0.5)
    }
}
