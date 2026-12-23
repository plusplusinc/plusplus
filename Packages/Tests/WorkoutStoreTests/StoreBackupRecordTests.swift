import Foundation
import SwiftData
import Testing
@testable import WorkoutStore

/// The records a backup holds, made from the stored rows: one per thing, every stored field as
/// stored, and the same bytes for the same row.
@Suite("Store backup records")
struct StoreBackupRecordTests {
    private let fixture: BackupFixture
    private typealias Document = BackupDocument

    init() throws {
        fixture = try BackupFixture()
    }

    @Test("A store of every kind makes one record per thing; a workout's and session's fields")
    func recordPerThing() async throws {
        let seeded = try await fixture.seedEveryKind()
        let records = try await fixture.store.backupRecords()
        #expect(records.map(\.kind).sorted { $0.rawValue < $1.rawValue } == [
            .customization, .equipment, .exercise, .weekPlan, .workout, .workoutSession,
        ])
        #expect(records.allSatisfy { $0.format == 1 && !$0.isDelete })

        let workout = try BackupFixture.document(
            Document.Workout.self,
            .workout,
            seeded.workout.id.uuidString,
            in: records,
        )
        #expect(workout.name == seeded.workout.name)
        #expect(workout.editedAt == BackupFixture.at(3))
        #expect(workout.rows.map(\.id) == seeded.workout.exercises.map(\.id))
        #expect(workout.rows.map(\.exerciseName) == ["Flat press", seeded.created.name])
        #expect(workout.rows.map(\.sets) == seeded.workout.exercises.map { $0.plan.sets })

        let session = try BackupFixture.document(
            Document.WorkoutSession.self,
            .workoutSession,
            seeded.finished.id.uuidString,
            in: records,
        )
        #expect(session.workoutID == seeded.workout.id)
        #expect(session.endedAt == BackupFixture.at(200))
        #expect(session.pausedSeconds == 1)
        #expect(session.pauseTimes == [BackupFixture.at(102), BackupFixture.at(103)])
        #expect(session.activity == "traditionalStrength")
        #expect(session.sets.map(\.id) == seeded.finished.sets.map(\.id))
        #expect(session.sets.map(\.reps) == [8, 8])
        #expect(session.sets.map(\.plannedReps) == [10, 10])
        #expect(session.sets.map(\.weightUnit) == Array(
            repeating: WeightUnit.pounds.rawValue,
            count: 2,
        ))
    }

    @Test("An exercise's, customization's, piece's, and week plan's records hold their fields")
    func otherKindsFields() async throws {
        let seeded = try await fixture.seedEveryKind()
        let records = try await fixture.store.backupRecords()
        let exercise = try BackupFixture.document(
            Document.Exercise.self,
            .exercise,
            seeded.created.id,
            in: records,
        )
        #expect(exercise.name == seeded.created.name)
        #expect(exercise.equipment == seeded.piece.id.rawValue)
        #expect(exercise.note == "Slow")

        let customization = try BackupFixture.document(
            Document.Customization.self,
            .customization,
            BackupFixture.benchID,
            in: records,
        )
        #expect(customization.name == "Flat press")
        #expect(customization.note == "Elbows in")
        #expect(customization.changed == "name")

        let piece = try BackupFixture.document(
            Document.Equipment.self,
            .equipment,
            seeded.piece.id.rawValue,
            in: records,
        )
        #expect(piece == Document.Equipment(
            id: seeded.piece.id.rawValue,
            name: "Blocks",
            createdAt: BackupFixture.at(1),
            property: "weight",
        ))

        let weekPlanKey = try #require(records.first { $0.kind == .weekPlan }?.key)
        let weekPlan = try BackupFixture.document(
            Document.WeekPlan.self,
            .weekPlan,
            weekPlanKey,
            in: records,
        )
        #expect(weekPlan.trainingDays == "2,4")
        #expect(weekPlan.workoutOrder == seeded.workout.id.uuidString)
        #expect(weekPlan.shuffleSeed == 7)
        #expect(weekPlan.editedAt == BackupFixture.at(4))
    }

    @Test("A finished session's document has exactly its allowed keys, and no Health id")
    func sessionKeys() async throws {
        let seeded = try await fixture.seedEveryKind()
        let healthID = UUID()
        try await fixture.store.markInHealth(seeded.finished.id, as: healthID)
        let records = try await fixture.store.backupRecords()
        let record = try BackupFixture.record(
            .workoutSession,
            seeded.finished.id.uuidString,
            in: records,
        )
        #expect(try BackupFixture.keys(of: record) == [
            "activity", "endedAt", "pauseTimes", "pausedSeconds", "sets", "startedAt",
            "workoutID", "workoutName",
        ])
        let payload = try #require(record.payload)
        let text = try #require(String(bytes: payload, encoding: .utf8)).lowercased()
        #expect(!text.contains(healthID.uuidString.lowercased()))
        #expect(!text.contains("health"))
    }

    @Test("""
    A row for an unknown exercise, a created exercise of an unknown measure, and a set with no \
    reps or time are each in their records
    """)
    func unreadableKept() async throws {
        let seeded = try await fixture.seedEveryKind()
        let context = fixture.context
        let workout = try #require(try context.fetch(FetchDescriptor<StoredWorkout>()).first)
        let unknownRow = StoredWorkoutExercise(id: UUID(), exerciseID: "sled-push", position: 9)
        context.insert(unknownRow)
        unknownRow.workout = workout
        let newer = StoredExercise(id: CreatedExercise.newID())
        newer.name = "Hold"
        newer.measure = "distance"
        context.insert(newer)
        let session = try #require(try context.fetch(FetchDescriptor<StoredWorkoutSession>())
            .first)
        let unreadable = StoredLoggedSet(id: UUID())
        unreadable.exerciseID = "sled-push"
        unreadable.position = 5
        context.insert(unreadable)
        unreadable.workoutSession = session
        try context.save()

        // The app's own reads leave all three out.
        let read = try await fixture.store.workout(seeded.workout.id, weightUnit: .pounds)
        #expect(read?.exercises.count == 2)
        #expect(try await fixture.store.exercises().exercise(id: newer.id) == nil)
        #expect(try await fixture.store.finishedWorkoutSessions().first?.sets.count == 2)

        let records = try await fixture.store.backupRecords()
        let rows = try BackupFixture.document(
            Document.Workout.self,
            .workout,
            seeded.workout.id.uuidString,
            in: records,
        ).rows
        #expect(rows.map(\.id) == seeded.workout.exercises.map(\.id) + [unknownRow.id])
        #expect(rows.last?.exerciseName == nil)
        let exercise = try BackupFixture.document(
            Document.Exercise.self,
            .exercise,
            newer.id,
            in: records,
        )
        #expect(exercise.measure == "distance")
        let sets = try BackupFixture.document(
            Document.WorkoutSession.self,
            .workoutSession,
            seeded.finished.id.uuidString,
            in: records,
        ).sets
        #expect(sets.map(\.id) == seeded.finished.sets.map(\.id) + [unreadable.id])
        #expect(sets.last?.reps == nil && sets.last?.seconds == nil)
    }

    @Test("A session in progress, and a workout kept empty under it, are records only once done")
    func inProgressIsNoRecord() async throws {
        let empty = Workout()
        try await fixture.store.save(empty, keepsEmpty: true)
        let running = WorkoutSession(
            workoutID: empty.id,
            workoutName: "",
            startedAt: BackupFixture.at(10),
        )
        try await fixture.store.save(running)
        #expect(try await fixture.store.backupRecords().isEmpty)

        var named = empty
        named.name = "Walk"
        try await fixture.store.save(named, keepsEmpty: true)
        try await fixture.store.save(running.finishing(at: BackupFixture.at(20)))
        let records = try await fixture.store.backupRecords()
        #expect(Set(records.map(\.key)) == [empty.id.uuidString, running.id.uuidString])
    }

    @Test("The same store makes the same bytes twice, after a relaunch, and after an open")
    func stableBytes() async throws {
        let seeded = try await fixture.seedEveryKind()
        let first = try await fixture.store.backupRecords()
        #expect(try await fixture.store.backupRecords() == first)
        #expect(try await fixture.relaunch().backupRecords() == first)
        _ = try await fixture.store.openWorkout(
            seeded.workout.id,
            weightUnit: .pounds,
            at: BackupFixture.at(900),
        )
        _ = try await fixture.store.launch(weightUnit: .pounds)
        _ = try await fixture.store.weekPlan()
        #expect(try await fixture.relaunch().backupRecords() == first)
    }

    @Test("""
    A date reads back from its text writing the same text again, to the millisecond, the \
    earliest a row defaults to included
    """)
    func datesRoundTrip() throws {
        let contract = "2026-12-15T11:42:07.250Z"
        #expect(try Document.text(of: Document.date(from: contract)) == contract)
        var generator = SystemRandomNumberGenerator()
        for _ in 0 ..< 1000 {
            let date = Date(timeIntervalSinceReferenceDate: .random(
                in: 0 ... 1_000_000_000,
                using: &generator,
            ))
            let text = Document.text(of: date)
            let read = try Document.date(from: text)
            #expect(Document.text(of: read) == text)
            #expect(abs(read.timeIntervalSince(date)) <= 0.0005)
        }
        for date in [Date.distantPast, BackupFixture.at(812_345_678.125)] {
            let piece = Document.Equipment(
                id: "equipment:x",
                name: "",
                createdAt: date,
                property: nil,
            )
            let data = try Document.encoded(piece)
            #expect(try Document.decoded(Document.Equipment.self, from: data) == piece)
        }
    }
}
