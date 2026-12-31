import Foundation
import Health
import SQLite3
import SwiftData
import Testing
@testable import Session
@testable import WorkoutRules
@testable import WorkoutStore

/// A launch that can't read one of the things it opens with makes no session, so nothing shows
/// without it and nothing saves over it, and the next try reads it all. A read fails while its
/// table is renamed from a connection of its own, as no read of a store that opened is known to,
/// and the store doesn't open while its file can't be read.
@Suite("Session opening on what is stored")
final class AppSessionOpeningTests {
    private let folder = URL.temporaryDirectory.appending(path: UUID().uuidString)
    private let url: URL
    private let push = Workout(name: "Push")
    private let curl = CreatedExercise(
        name: "Cable curl",
        muscleGroups: [.arms],
        equipment: [.dumbbells],
    )

    init() throws {
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        url = folder.appending(path: "PlusPlus.store")
    }

    deinit {
        try? FileManager.default.removeItem(at: folder)
    }

    private func open() async throws -> AppSession {
        try await AppSession(
            opening: Store.open(at: url),
            weightUnit: .pounds,
            namer: .muscleGroupsOnly,
            health: HealthSaving(client: .unavailable),
        )
    }

    /// Each with what launch opens on read without it: a workout in progress reads no routine,
    /// and the list after a finish no exercises.
    @Test("A routine that can't be read opens nothing, and the next try has it as stored")
    func unreadRoutine() async throws {
        let store = try Store.open(at: url)
        try await store.save(push)
        try await store.save(Subroutine(trainingDays: [2, 4], order: [push.id]))
        let running = WorkoutSession(workoutID: push.id, workoutName: "Push", startedAt: .now)
        try await store.save(running)

        try execute("ALTER TABLE ZSTOREDWEEKPLAN RENAME TO HIDDEN")
        await #expect(throws: (any Error).self) { try await self.open() }
        try execute("ALTER TABLE HIDDEN RENAME TO ZSTOREDWEEKPLAN")

        let session = try await open()
        #expect(session.routine.first.trainingDays == [2, 4])
        #expect(session.routine.first.order == [push.id])
        #expect(session.workoutSession?.id == running.id)
    }

    @Test("Created exercises that can't be read open nothing, and the next try has them")
    func unreadExercises() async throws {
        let store = try Store.open(at: url)
        try await store.save(push, at: .now.addingTimeInterval(-60))
        try await store.save(curl)
        try await store.save(
            WorkoutSession(
                workoutID: push.id,
                workoutName: "Push",
                startedAt: .now.addingTimeInterval(-30),
            ).finishing(at: .now),
        )

        try execute("ALTER TABLE ZSTOREDEXERCISE RENAME TO HIDDEN")
        await #expect(throws: (any Error).self) { try await self.open() }
        try execute("ALTER TABLE HIDDEN RENAME TO ZSTOREDEXERCISE")

        let session = try await open()
        #expect(session.screen == .workouts)
        #expect(session.exercises.exercise(id: curl.id)?.name == "Cable curl")
    }

    @Test("A store that can't open opens nothing, and the next try opens it whole")
    func unopened() async throws {
        try await Store.open(at: url).save(push)
        let files = FileManager.default
        let path = url.path(percentEncoded: false)

        try files.setAttributes([.posixPermissions: 0], ofItemAtPath: path)
        await #expect(throws: (any Error).self) { try await self.open() }
        try files.setAttributes([.posixPermissions: 0o644], ofItemAtPath: path)

        #expect(try await open().current == push)
    }

    private func execute(_ sql: String) throws {
        var database: OpaquePointer?
        defer { sqlite3_close(database) }
        guard sqlite3_open(url.path, &database) == SQLITE_OK,
              sqlite3_exec(database, sql, nil, nil, nil) == SQLITE_OK
        else {
            throw SQLiteFailure(message: String(cString: sqlite3_errmsg(database)))
        }
    }

    private struct SQLiteFailure: Error {
        let message: String
    }
}
