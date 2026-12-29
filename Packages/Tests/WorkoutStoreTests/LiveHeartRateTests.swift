import Foundation
import Testing
@testable import WorkoutStore

@Suite("A running workout's heart rate line")
struct LiveHeartRateTests {
    private static let start = Date(timeIntervalSinceReferenceDate: 800_000_000)

    /// Just started, with nothing planned: a line needs none of it.
    private static let live = LiveWorkout(
        workout: Workout(name: "Bench"),
        workoutSession: WorkoutSession(
            workoutID: UUID(),
            workoutName: "Bench",
            startedAt: start,
        ),
    )

    private static func reading(_ second: Double, _ beats: Double = 100) -> HeartRate {
        HeartRate(beatsPerMinute: beats, at: start + second)
    }

    private func line(
        _ readings: [HeartRate],
        at second: Double,
        isFresh: Bool = true,
        in live: LiveWorkout = live,
    ) -> LiveHeartRate {
        live.heartRate(with: readings, isFresh: isFresh, exercises: [], at: Self.start + second)
    }

    @Test("Five minutes across from the start, then the whole workout, now moving with the time")
    func spans() {
        #expect(line([], at: 0).now == 0)
        #expect(line([], at: 30).now == 0.1)
        #expect(line([], at: 300).now == 1)
        #expect(line([], at: 900).now == 1)
        let late = line([Self.reading(300), Self.reading(900)], at: 900)
        #expect(late.runs.flatMap { $0.map(\.at) } == [1.0 / 3, 1])
    }

    @Test("Nothing read yet: no line, over 70 to 130 with lines at 80, 100, and 120")
    func waiting() {
        let line = line([], at: 5)
        #expect(line.runs.isEmpty && line.gaps.isEmpty)
        #expect(line.range == 70 ... 130)
        #expect(line.lines == [80, 100, 120])
        #expect(line.summary == nil)
    }

    @Test("One reading is a line, one from Start's countdown at the start")
    func first() {
        #expect(line([Self.reading(6)], at: 9).runs.map { $0.map(\.at) } == [[0.02]])
        #expect(line([Self.reading(-3)], at: 0).runs.map { $0.map(\.at) } == [[0]])
        #expect(line([Self.reading(-3), Self.reading(6)], at: 9).runs.first?.map(\.at) == [0.02])
    }

    @Test("The range widens by tens as readings leave it, never narrower than it starts")
    func widens() {
        #expect(line([Self.reading(0, 100)], at: 5).range == 70 ... 130)
        #expect(line([Self.reading(0, 64), Self.reading(5, 151)], at: 5).range == 60 ... 160)
        #expect(line([Self.reading(0, 100), Self.reading(5, 151)], at: 5).lines.count == 3)
    }

    @Test("Level on to now while fresh; once stopped, and over a break, a gap")
    func gaps() {
        let readings = [Self.reading(0, 100), Self.reading(30, 120)]
        #expect(line(readings, at: 45).gaps.isEmpty)
        let stopped = line(readings, at: 90, isFresh: false)
        #expect(stopped.gaps.map(\.from.at) == [0.1])
        #expect(stopped.gaps.map(\.from.beats) == [120])
        #expect(stopped.gaps.map(\.to) == [0.3])
        let back = line(readings + [Self.reading(150, 90)], at: 150)
        #expect(back.runs.count == 2)
        #expect(back.gaps.map(\.to) == [0.5])
    }

    @Test("It ends at the newest reading itself, however many there are")
    func ends() {
        let readings = (0 ..< 400).map { Self.reading(Double($0) * 5, $0 == 399 ? 131 : 100) }
        let line = line(readings, at: 1995)
        #expect(line.runs.last?.last?.beats == 131)
        #expect(line.runs.last?.last?.at == 1)
        #expect(line.runs.joined().count < 130)
    }

    @Test("Low, average, and high from a minute of readings on")
    func summary() throws {
        let readings = (0 ... 12).map { Self.reading(Double($0) * 5, 96 + Double($0 * $0) / 2.7) }
        #expect(line(Array(readings.dropLast()), at: 60).summary == nil)
        let summary = try #require(line(readings, at: 63).summary)
        #expect(summary.low == 96)
        #expect(summary.high == 149)
        #expect(summary.figures() == ["low 96", "avg \(summary.average)", "high 149"])
        #expect(summary.spoken()
            == "Low 96, average \(summary.average), high 149 beats per minute")
    }

    @Test("How long since the last reading: seconds under a minute, then whole minutes")
    func ago() {
        let text = { (second: Double, locale: String) in
            Self.reading(0).agoText(at: Self.start + second, locale: Locale(identifier: locale))
        }
        // The device's clock may be set back.
        #expect(text(-5, "en_US") == "last reading 0s ago")
        #expect(text(59.9, "en_US") == "last reading 59s ago")
        #expect(text(60, "en_US") == "last reading 1 min ago")
        #expect(text(1200 * 60, "en_US") == "last reading 1,200 min ago")
        #expect(text(1200 * 60, "de_DE") == "last reading 1.200 min ago")
    }

    @Test("In a pause it stands still, with none of the pause's readings")
    func paused() {
        var live = Self.live
        live.workoutSession.pausedAt = Self.start + 60
        let line = line([Self.reading(55), Self.reading(70, 60)], at: 200, in: live)
        #expect(line.now == 0.2)
        #expect(line.runs.map { $0.map(\.beats) } == [[100]])
    }

    @Test("Once resumed, the pause's readings are left out, and it picks up where it stopped")
    func resumed() {
        var live = Self.live
        live.workoutSession = WorkoutSession(
            workoutID: UUID(),
            workoutName: "Bench",
            startedAt: Self.start,
            pausedSeconds: 120,
            pauses: [DateInterval(start: Self.start + 100, duration: 120)],
        )
        let readings = stride(from: 0.0, through: 700, by: 5).map {
            Self.reading($0, (101 ..< 220).contains($0) ? 60 : 120)
        }
        let line = line(readings, at: 700, in: live)
        #expect(line.summary?.low == 120)
        #expect(line.runs.count == 2)
        #expect(line.runs[0].last?.at == line.runs[1].first?.at)
    }

    @Test("A set is on the line with its beats; on a gap, at its level, with none")
    func sets() {
        var live = Self.live
        live.workoutSession.sets = [(1, 20.0), (2, 100)].map { round, second in
            let numbers = SetNumbers(target: .reps(8), weight: nil)
            return LoggedSet(
                row: LogFixture.row,
                exerciseID: "bench",
                exerciseName: "Bench",
                round: round,
                side: nil,
                numbers: numbers,
                plannedNumbers: numbers,
                loggedAt: Self.start + second,
            )
        }
        let drawn = live.heartRate(
            with: [Self.reading(0, 100), Self.reading(30, 130)],
            isFresh: false,
            exercises: live.workoutSession.loggedExercises(in: .builtIn),
            at: Self.start + 120,
        )
        #expect(drawn.sets.map(\.beats) == [120, nil])
        #expect(drawn.sets.map { $0.lineBeats.rounded() } == [120, 130])
        #expect(drawn.sets[0].detail().hasSuffix(" · 120 bpm"))
        #expect(drawn.sets[0].spoken().hasPrefix("Bench, set 1 of 2, 8 reps, 120 beats per minute"))
        #expect(drawn.sets[1].detail().hasPrefix("Set 2 of "))
        #expect(!drawn.sets[1].detail().contains("bpm"))
    }
}
