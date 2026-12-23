import Foundation
import SwiftData
import Testing
@testable import WorkoutStore

/// A store over an in-memory container holding one of every stored thing, for the backup's
/// tests. A second store on the container is a relaunch; `context` writes rows the app's own
/// saves never would, as a newer build might.
struct BackupFixture {
    let container: ModelContainer
    let store: Store
    let context: ModelContext

    init() throws {
        container = try WorkoutStoreContainer.make(mode: .inMemory, schema: Store.schema)
        store = Store(modelContainer: container)
        context = ModelContext(container)
    }

    static func at(_ seconds: TimeInterval) -> Date {
        Date(timeIntervalSinceReferenceDate: seconds)
    }

    func relaunch() -> Store {
        Store(modelContainer: container)
    }

    /// What `seedEveryKind()` stored.
    struct Seeded {
        var workout: Workout
        var finished: WorkoutSession
        var created: CreatedExercise
        var piece: CreatedEquipment
        var customizedID: String
    }

    static let benchID = "barbell-bench-press"

    /// A workout of a built-in and a created exercise, one finished session of two sets, the
    /// created exercise, a piece of equipment, a customized built-in with a note, and a week plan.
    @discardableResult
    func seedEveryKind() async throws -> Seeded {
        let piece = CreatedEquipment(name: "Blocks", createdAt: Self.at(1), property: .weight)
        try await store.save(piece)
        let created = CreatedExercise(
            name: "Hip flexor stretch on blocks",
            muscleGroups: [.legs],
            equipment: [piece.id],
            createdAt: Self.at(2),
            note: "Slow",
        )
        try await store.save(created)
        let bench = try #require(Exercise.builtIn(id: Self.benchID))
        var settings = bench.settings
        settings.name = "Flat press"
        try await store.save(Customization(of: bench, to: settings))
        try await store.saveNote("Elbows in", ofBuiltIn: Self.benchID)
        let list = try await store.exercises()
        let workout = try Workout(name: "Push day, then a long walk home", exercises: [
            WorkoutExercise(
                exercise: #require(list.exercise(id: Self.benchID)),
                weightUnit: .pounds,
            ),
            WorkoutExercise(exercise: #require(list.exercise(id: created.id)), weightUnit: .pounds),
        ])
        try await store.save(workout, at: Self.at(3))
        let row = workout.exercises[0]
        let sets = (1 ... 2).map { round in
            LoggedSet(
                row: row.id,
                exerciseID: row.exercise.id,
                exerciseName: row.exercise.name,
                round: round,
                side: nil,
                numbers: SetNumbers(target: .reps(8), weight: Weight(135, .pounds)),
                plannedNumbers: SetNumbers(target: .reps(10), weight: Weight(135, .pounds)),
                loggedAt: Self.at(Double(100 + round)),
            )
        }
        let finished = WorkoutSession(
            workoutID: workout.id,
            workoutName: workout.name,
            startedAt: Self.at(100),
            pausedSeconds: 1,
            pauses: [DateInterval(start: Self.at(102), end: Self.at(103))],
            sets: sets,
            healthActivity: .traditionalStrength,
        ).finishing(at: Self.at(200))
        try await store.save(finished)
        try await store.save(
            WeekPlan(trainingDays: [2, 4], order: [workout.id], seed: 7),
            at: Self.at(4),
        )
        return Seeded(
            workout: workout,
            finished: finished,
            created: created,
            piece: piece,
            customizedID: Self.benchID,
        )
    }

    /// The record of `kind` under `key` among `records`.
    static func record(
        _ kind: BackupRecord.Kind,
        _ key: String,
        in records: [BackupRecord],
    ) throws -> BackupRecord {
        try #require(records.first { $0.kind == kind && $0.key == key })
    }

    /// The document of the record of `kind` under `key` among `records`.
    static func document<Document: Decodable>(
        _: Document.Type,
        _ kind: BackupRecord.Kind,
        _ key: String,
        in records: [BackupRecord],
    ) throws -> Document {
        try BackupDocument.decoded(
            Document.self,
            from: #require(record(kind, key, in: records).payload),
        )
    }

    /// The payload's top-level keys.
    static func keys(of record: BackupRecord) throws -> Set<String> {
        let object = try JSONSerialization.jsonObject(with: #require(record.payload))
        return try Set(#require(object as? [String: Any]).keys)
    }
}
