import Foundation
import Testing
@testable import WorkoutStore

@Suite("A finished workout's list, and where its rows are on the heart rate line")
struct FinishedItemTests {
    private let start = Date(timeIntervalSinceReferenceDate: 800_000_000)

    /// A workout of `names`, two sets each, `rest` seconds after each, the first two joined with
    /// `joins`.
    private func workout(_ names: String..., joins: Bool = false, rest: Int = 0) throws -> Workout {
        var workout = try Workout(name: "", exercises: names.map { name in
            try .builtIn(name) {
                $0.sets = 2
                $0.rest = .byHand(seconds: rest)
            }
        })
        if joins {
            workout.join(workout.exercises[0].id, .below)
        }
        return workout
    }

    /// `workout` with the sets of `order` logged 100 s apart, over 1000 s.
    private func done(_ workout: Workout, _ order: [PlannedSet]? = nil) throws -> FinishedWorkout {
        var session = WorkoutSession(workoutID: workout.id, workoutName: "", startedAt: start)
        for (index, set) in (order ?? workout.setOrder).enumerated() {
            let row = try #require(workout.exercises.first { $0.id == set.row })
            session = session.logging(
                set, of: row, at: start.addingTimeInterval(Double(index + 1) * 100),
            )
        }
        return FinishedWorkout(
            workoutSession: session.finishing(at: start.addingTimeInterval(1000)),
            workout: workout,
        )
    }

    private func spans(_ finished: FinishedWorkout) -> [HeartRateSpan] {
        HeartRateReadings([], of: finished.workoutSession).spans(
            of: finished.workoutSession.loggedExercises(in: .builtIn),
            in: finished.workout,
        )
    }

    @Test("An exercise in two rows is two after Finish, each its own sets, and one in Log")
    func twice() throws {
        let finished = try done(workout("Pull-up", "Plank", "Pull-up"))
        let items = finished.items(in: .builtIn)
        #expect(items.map(\.name) == ["Pull-up", "Plank", "Pull-up"])
        #expect(items.map { $0.logged?.rounds.count } == [2, 2, 2])
        let inLog = finished.workoutSession.items(in: .builtIn, of: finished.workout)
        #expect(inLog.map(\.name) == ["Pull-up", "Plank"])
        #expect(inLog.map { $0.logged?.rounds.count } == [4, 2])
    }

    @Test("One done in a row since taken out comes last")
    func takenOut() throws {
        let finished = try done(workout("Pull-up", "Plank"))
        var after = finished.workout
        after.exercises.removeFirst()
        let items = FinishedWorkout(workoutSession: finished.workoutSession, workout: after)
            .items(in: .builtIn)
        #expect(items.map(\.name) == ["Plank", "Pull-up"])
        #expect(items.allSatisfy { $0.logged != nil })
    }

    @Test("A superset is joined in both, and its rounds are one stretch for each of its rows")
    func superset() throws {
        let finished = try done(workout("Pull-up", "Push-up", "Plank", joins: true))
        let items = finished.items(in: .builtIn)
        #expect(items.map(\.joinsNext) == [true, false, false])
        #expect(finished.workoutSession.items(in: .builtIn, of: finished.workout)
            .map(\.joinsNext) == [true, false, false])
        let spans = spans(finished)
        #expect(items.stretches(of: items[0].id, on: spans) == [0 ... 0.3])
        #expect(items.stretches(of: items[1].id, on: spans) == [0.1 ... 0.4])
        #expect(items.stretches(of: items[2].id, on: spans).count == 1)
    }

    @Test("One gone back to has a stretch each time")
    func wentBack() throws {
        let workout = try workout("Pull-up", "Push-up")
        let order = workout.setOrder
        let finished = try done(workout, [order[0], order[2], order[1], order[3]])
        let items = finished.items(in: .builtIn)
        #expect(items.stretches(of: items[0].id, on: spans(finished)) == [0 ... 0.1, 0.2 ... 0.3])
    }

    @Test("A place in a rest is the row's whose set was just done, and before any, the first's")
    func places() throws {
        var workout = try workout("Pull-up", "Push-up")
        for index in workout.exercises.indices {
            workout.exercises[index].plan.rest = .byHand(seconds: 50)
        }
        let finished = try done(workout)
        let items = finished.items(in: .builtIn)
        let spans = spans(finished)
        #expect([0, 0.22, 0.26, 1].map { items.item(at: $0, on: spans) }
            == [items[0].id, items[0].id, items[1].id, items[1].id])
    }

    private func readings(
        _ finished: FinishedWorkout,
        _ peaks: [Int: Double],
    ) -> HeartRateReadings {
        HeartRateReadings((0 ... 100).map { index in
            HeartRate(
                beatsPerMinute: peaks[index] ?? 100,
                at: start.addingTimeInterval(Double(index) * 10),
            )
        }, of: finished.workoutSession)
    }

    @Test("Its heart rates are those in its own time, not in another's sets between")
    func ownReadings() throws {
        let finished = try done(workout("Pull-up", "Push-up", joins: true))
        // A peak in the second row's first set, and a lower one in the first's second.
        let readings = readings(finished, [15: 180, 25: 150])
        let items = finished.items(in: .builtIn)
        let summaries = items.map {
            HeartRateSummary(of: items.readings(of: $0.id, in: readings, on: spans(finished)))
        }
        #expect(summaries.map { $0?.high } == [150, 180])
        // Its own 21 or so at 100 but for the peak.
        #expect(summaries.map { $0?.average } == [102, 104])
    }

    @Test("Its highest and lowest are its own time's, each the first time it was reached")
    func extremes() throws {
        let finished = try done(workout("Pull-up", "Push-up", joins: true))
        // In a set of the second row, far over and under what the first row has.
        let readings = readings(finished, [2: 150, 8: 90, 13: 60, 15: 180, 25: 150, 28: 90])
        let items = finished.items(in: .builtIn)
        let own = try #require(
            items.extremes(of: items[0].id, in: readings, on: spans(finished)),
        )
        #expect([own.high, own.low].map(\.beats) == [150, 90])
        #expect([own.high, own.low].map { $0.at.timeIntervalSince(start) } == [20, 80])
        #expect(own.spoken(locale: Locale(identifier: "en_US"))
            == "High 150, low 90 beats per minute")
    }

    @Test("Its heart rates count one in a rest between its sets")
    func readingsInARest() throws {
        let finished = try done(workout("Pull-up", rest: 60))
        let items = finished.items(in: .builtIn)
        let own = items.readings(
            of: items[0].id,
            in: readings(finished, [12: 170]),
            on: spans(finished),
        )
        let peak = try #require(own.max { $0.beatsPerMinute < $1.beatsPerMinute })
        #expect(peak.beatsPerMinute == 170)
        #expect(!spans(finished).contains { $0.start <= 0.12 && $0.end >= 0.12 })
    }

    @Test("One too short to have been read in has the reading nearest it, unless none is near")
    func shortReadings() throws {
        let row = try Workout(name: "", exercises: [.builtIn("Plank") {
            $0.sets = 1
            $0.target = .time(seconds: 2)
        }])
        let finished = try done(row)
        let items = finished.items(in: .builtIn)
        let own = { (seconds: [Double]) in
            items.readings(
                of: items[0].id,
                in: HeartRateReadings(seconds.map {
                    HeartRate(beatsPerMinute: $0, at: start.addingTimeInterval($0))
                }, of: finished.workoutSession),
                on: spans(finished),
            ).map(\.beatsPerMinute)
        }
        #expect(own([80, 95, 104, 140]) == [104])
        #expect(own([20, 160]) == [])
    }

    @Test("The line is thinned, but goes through the highest and the lowest")
    func lineThroughEnds() throws {
        let finished = try done(workout("Pull-up"))
        let read = (0 ..< 1000).map { second in
            HeartRate(
                beatsPerMinute: [500: 170, 700: 80][second] ?? 120,
                at: start.addingTimeInterval(Double(second)),
            )
        }
        let line = HeartRateReadings(read, of: finished.workoutSession).line()
        let beats = line?.runs.joined().map(\.beats) ?? []
        #expect(beats.contains(170))
        #expect(beats.contains(80))
        #expect(beats.count < 200)
    }

    @Test("A row's own line is its time alone, its superset's sets left out, a little apart")
    func ownLine() throws {
        let finished = try done(workout("Pull-up", "Push-up", joins: true))
        // In a set of the second row, then in the first's second.
        let readings = readings(finished, [15: 180, 25: 150])
        let items = finished.items(in: .builtIn)
        let own = try #require(
            items.heartRate(of: items[0].id, in: readings, on: spans(finished)),
        )
        // Two sets of the same length, with no rest.
        #expect(own.sets.count == 2)
        #expect(own.line.runs.count == 2)
        let places = own.line.runs.joined().map(\.at)
        #expect(places.first == 0)
        #expect(abs((places.last ?? 0) - 1) < 0.0001)
        #expect(own.sets[0].upperBound < 0.5 && own.sets[1].lowerBound > 0.5)
        let peak = try #require(own.line.runs.joined().max { $0.beats < $1.beats })
        #expect(peak.beats == 150)
        #expect(own.sets[1].contains(peak.at))
    }

    @Test("A row read in once has no line")
    func noLine() throws {
        let finished = try done(workout("Pull-up", "Push-up"))
        let items = finished.items(in: .builtIn)
        let readings = HeartRateReadings(
            [HeartRate(beatsPerMinute: 120, at: start.addingTimeInterval(50))],
            of: finished.workoutSession,
        )
        #expect(items.heartRate(of: items[0].id, in: readings, on: spans(finished)) == nil)
    }
}
