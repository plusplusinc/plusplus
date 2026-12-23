import Foundation
import Testing
@testable import WorkoutStore

@Suite("An exercise's past times in the log")
struct ExerciseTimesTests {
    private typealias Fixture = LogFixture

    @Test("An exercise's times come back newest first, each with its workout and rounds")
    func timesNewestFirst() throws {
        let oldestSets = [
            Fixture.set("bench", round: 1, .reps(5), Fixture.pounds(135)),
            Fixture.set("bench", round: 2, .reps(4), Fixture.pounds(135)),
        ]
        let middleSets = [
            Fixture.set("side-plank", .time(seconds: 30), side: .left),
            Fixture.set("side-plank", .time(seconds: 25), side: .right),
            Fixture.set("bench", .reps(6), Fixture.pounds(135)),
        ]
        let newestSets = [
            Fixture.set("side-plank", .time(seconds: 35), side: .left),
            Fixture.set("side-plank", .time(seconds: 35), side: .right),
            Fixture.set("bench", .reps(5), Fixture.pounds(145)),
        ]
        let oldest = Fixture.workoutSession(daysAgo: 6, oldestSets, name: "Upper A")
        let middle = Fixture.workoutSession(daysAgo: 4, middleSets, name: "Full body")
        let without = Fixture.workoutSession(daysAgo: 3, [Fixture.set("plank", .reps(1))])
        let newest = Fixture.workoutSession(daysAgo: 1, newestSets, name: "Upper B")
        let log = WorkoutLog(workoutSessions: [middle, oldest, newest, without])

        let bench = log.times(of: "bench", in: .builtIn)
        #expect(bench.map(\.workoutSessionID) == [newest.id, middle.id, oldest.id])
        #expect(bench.map(\.workoutName) == ["Upper B", "Full body", "Upper A"])
        #expect(bench.map(\.startedAt) == [newest.startedAt, middle.startedAt, oldest.startedAt])
        #expect(bench.map(\.exercise.rounds.count) == [1, 1, 2])

        let sidePlank = try #require(log.times(of: "side-plank", in: .builtIn).last)
        #expect(sidePlank.workoutSessionID == middle.id)
        #expect(sidePlank.exercise.rounds[0].sides.map(\.side) == [.left, .right])
        #expect(log.times(of: "squat", in: .builtIn).isEmpty)
    }

    @Test("The last time before a date is the newest that finished before it, in any workout")
    func lastTimeBefore() {
        let older = Fixture.workoutSession(daysAgo: 6, [Fixture.set("bench", .reps(4))])
        let other = Fixture.workoutSession(
            daysAgo: 4,
            [Fixture.set("bench", .reps(6))],
            name: "Another workout",
        )
        let without = Fixture.workoutSession(daysAgo: 2, [Fixture.set("plank", .reps(1))])
        let log = WorkoutLog(workoutSessions: [without, older, other])

        let last = log.lastTime(of: "bench", before: without.startedAt, in: .builtIn)
        #expect(last?.workoutSessionID == other.id)
        #expect(last?.exercise.topSet.numbers.target == .reps(6))
        // Finished after the date it is asked before: the one before that.
        let midway = other.endedAt?.addingTimeInterval(-1) ?? .distantPast
        #expect(log.lastTime(of: "bench", before: midway, in: .builtIn)?.workoutSessionID
            == older.id)
        #expect(log.lastTime(of: "bench", before: older.startedAt, in: .builtIn) == nil)
    }

    @Test("A lookup in a log of 1,000 workouts reads only the workouts that hold the exercise")
    func lookupReadsOnlyItsWorkouts() {
        let workoutSessions = (0 ..< 1000).map { day in
            let exercise = day.isMultiple(of: 250) ? "bench" : "plank"
            let sets = (1 ... 24).map { Fixture.set(exercise, round: $0, .reps(5)) }
            return Fixture.workoutSession(daysAgo: day, sets)
        }
        let log = WorkoutLog(workoutSessions: workoutSessions)
        let holding = [0, 250, 500, 750].map { workoutSessions[$0].id }
        // The index is built with the log: the lookup's workouts are these four alone, newest
        // first, of which the last time regroups the first before the date.
        #expect(log.holding("bench").map(\.id) == holding)
        #expect(log.lastTime(of: "bench", before: workoutSessions[1].startedAt, in: .builtIn)?
            .workoutSessionID == holding[1])
    }
}
