import Foundation
import SwiftData
import Testing
@testable import WorkoutRules
@testable import WorkoutStore

/// Rows a V32 store can hold that `StoreWholeFixture` has none of: the newest fields, and the
/// fields left empty by a row stored before they existed, which stay empty through every update.
extension StoreUpgradeTests {
    @Test(
        "A V32 store's distances, last numbers, ride target, own numbers, and jump open as stored",
    )
    func upgradeNewestFields() async throws {
        let url = try StoreFile.newURL()
        defer { StoreFile.remove(url) }
        let ids = StoreWholeFixture()
        let sessions = ids.sessions()
        try ids.write(sessions, at: url)
        let runID = UUID()
        try Self.writeNewestFields(run: runID, ownNumbersOn: ids, at: url)

        let store = try Store.open(at: url)
        try await Self.expectGarage(store.workout(ids.garageID, weightUnit: .pounds), ids)
        let run = try #require(try await store.workout(runID, weightUnit: .pounds))
        var plan = ExercisePlan(sets: 2, target: .distance(Distance(3.1, .miles)))
        plan.distanceBySet = SetValues(isVariable: true, values: [3.1, 2])
        #expect(run.exercises.first?.plan == plan)
        #expect(run.exercises.last?.plan.heartRateTarget
            == .range(HeartRateRange(low: 118, high: 136)))
        #expect(try await store.lastNumbers() == ["running": LastNumbers(
            numbers: PlanNumbers(
                sets: 2,
                distance: Distance(5, .kilometers),
                distanceBySet: SetValues(isVariable: true, values: [5, 4]),
            ),
            setAt: StoreWholeFixture.at(50),
        )])
        var running = sessions[2]
        running.ownNumbers = SetOwnNumbers(
            set: PlannedSet(row: ids.plank.id, round: 2, side: nil),
            target: .distance(Distance(400, .meters)),
            weight: Weight(12.5, .kilograms),
        )
        running.jump = PlannedSet(row: ids.plank.id, round: 3, side: nil)
        #expect(try await store.launch(weightUnit: .pounds).workoutSession == running)
    }

    @Test("A session from before pauses and names were kept opens as it was, then keeps both")
    func upgradeOldestRows() async throws {
        let url = try StoreFile.newURL()
        defer { StoreFile.remove(url) }
        let at = StoreWholeFixture.at
        let id = UUID()
        do {
            let schema = Schema(versionedSchema: StoreSchemaV32.self)
            let context = try ModelContext(StoreFile.open(schema, at: url))
            let session = StoreSchemaV32.StoredWorkoutSession(id: id)
            session.workoutID = UUID()
            session.workoutName = "Upper"
            session.startedAt = at(1000)
            (session.pausedAt, session.pausedSeconds) = (at(1100), 20)
            context.insert(session)
            let set = StoreSchemaV32.StoredLoggedSet(id: UUID())
            (set.rowID, set.exerciseID, set.round) = (UUID(), "push-up", 1)
            (set.reps, set.plannedReps, set.loggedAt) = (10, 10, at(1005))
            context.insert(set)
            set.workoutSession = session
            try context.save()
        }

        let store = try Store.open(at: url)
        var running = try #require(try await store.launch(weightUnit: .pounds).workoutSession)
        #expect(running.pausedAt == at(1100))
        #expect(running.pausedSeconds == 20)
        #expect(running.pauses.isEmpty)
        #expect(running.sets.map(\.exerciseName) == [nil])
        #expect(running.sets.map(\.clockWhenLogged) == [nil])
        #expect(running.sets.map(\.numbers.target) == [.reps(10)])

        running = running.resuming(at: at(1150)).pausing(at: at(1200)).finishing(at: at(1210))
        try await store.save(running)
        let kept = try #require(try await Store.open(at: url).finishedWorkoutSessions().first)
        #expect(kept == running)
        #expect(kept.id == id)
        #expect(kept.pauses.first == DateInterval(start: at(1100), end: at(1150)))
        #expect(kept.pausedSeconds == 20 + 50 + 10)
    }

    /// Writes into the V32 store at `url` a workout of a run by distance and a ride held to a
    /// range, the run's numbers last set, and, on the session in progress, its second plank's own
    /// numbers and a jump to its third.
    private static func writeNewestFields(
        run id: UUID,
        ownNumbersOn ids: StoreWholeFixture,
        at url: URL,
    ) throws {
        let schema = Schema(versionedSchema: StoreSchemaV32.self)
        let context = try ModelContext(StoreFile.open(schema, at: url))
        let workout = StoreSchemaV32.StoredWorkout(id: id)
        let run = StoreSchemaV32.StoredWorkoutExercise(
            id: UUID(),
            exerciseID: "running",
            position: 0,
        )
        (run.sets, run.distance, run.distanceUnit) = (2, 3.1, DistanceUnit.miles.rawValue)
        (run.setDistances, run.isDistanceVariable) = ([3.1, 2], true)
        let ride = StoreSchemaV32.StoredWorkoutExercise(
            id: UUID(),
            exerciseID: "cycling",
            position: 1,
        )
        (ride.sets, ride.heartRateLow, ride.heartRateHigh) = (3, 118, 136)
        context.insert(workout)
        workout.exercises = [run, ride]
        let last = StoreSchemaV32.StoredLastNumbers(exerciseID: "running")
        (last.setAt, last.sets) = (StoreWholeFixture.at(50), 2)
        (last.distance, last.distanceUnit) = (5, DistanceUnit.kilometers.rawValue)
        last.setDistances = [5, 4]
        context.insert(last)
        for session in try context.fetch(FetchDescriptor<StoreSchemaV32.StoredWorkoutSession>())
            where session.id == ids.runningID
        {
            (session.ownRowID, session.ownRound) = (ids.plank.id, 2)
            (session.ownDistance, session.ownDistanceUnit) = (400, DistanceUnit.meters.rawValue)
            (session.ownWeight, session.ownWeightUnit) = (12.5, WeightUnit.kilograms.rawValue)
            (session.jumpRowID, session.jumpRound) = (ids.plank.id, 3)
        }
        try context.save()
    }
}
