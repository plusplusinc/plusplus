import Foundation
import Health
import SQLite3
import SwiftData
import Testing
@testable import Session
@testable import WorkoutStore

/// A launch whose read of the week plan failed: the edits made since show, and are made to the
/// stored plan once a read loads it, never saved over it before. The read fails while the plan's
/// table is renamed from a connection of its own, as no read of a store that opened is known to.
@Suite("Session week plan that didn't load at launch")
final class AppSessionUnreadWeekTests {
    private let folder = URL.temporaryDirectory.appending(path: UUID().uuidString)
    private let url: URL
    private let container: ModelContainer
    private let push = Workout(name: "Push")
    private let pull = Workout(name: "Pull")
    private let legs = Workout(name: "Legs")

    init() async throws {
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        url = folder.appending(path: "PlusPlus.store")
        container = try ModelContainer(
            for: Store.schema,
            configurations: ModelConfiguration(schema: Store.schema, url: url),
        )
        for workout in [push, pull, legs] {
            try await relaunch().save(workout, at: Date(timeIntervalSinceReferenceDate: 1))
        }
        try await relaunch().save(WeekPlan(trainingDays: [2, 4], order: [push.id, pull.id]))
    }

    deinit {
        try? FileManager.default.removeItem(at: folder)
    }

    private func relaunch() -> Store {
        Store(modelContainer: container)
    }

    private func session() -> AppSession {
        AppSession(
            launch: .workout(push),
            weekPlan: nil,
            store: relaunch(),
            namer: .muscleGroupsOnly,
            health: HealthSaving(client: .unavailable),
        )
    }

    @Test("Edits are made to the stored plan once it loads, and saved")
    func editsMadeToStored() async throws {
        let session = session()
        // Tapped on the empty plan showing: each chooses, and is made so to the stored one.
        session.toggleTrainingDay(2)
        session.toggleTrainingDay(3)
        session.addToWeek(legs.id)
        #expect(session.weekPlan.trainingDays == [2, 3])
        await session.weekPlanLanded()
        #expect(session.weekPlan.trainingDays == [2, 3, 4])
        #expect(session.weekPlan.order == [push.id, pull.id, legs.id])
        let read = try await relaunch().weekPlan()
        #expect(read.trainingDays == [2, 3, 4])
        #expect(read.order == [push.id, pull.id, legs.id])
        // Read once, the plan saves as any does.
        session.toggleTrainingDay(4)
        await session.weekPlanLanded()
        #expect(try await relaunch().weekPlan().trainingDays == [2, 3])
    }

    @Test("A read that fails again saves nothing, and keeps the edits for the next")
    func failedReadKeepsEdits() async throws {
        let session = session()
        try hidePlan()
        session.toggleTrainingDay(3)
        session.addToWeek(legs.id)
        await session.weekPlanLanded()
        #expect(session.weekPlan.trainingDays == [3])
        try showPlan()
        #expect(try await relaunch().weekPlan().trainingDays == [2, 4])
        session.toggleTrainingDay(5)
        await session.weekPlanLanded()
        let read = try await relaunch().weekPlan()
        #expect(read.trainingDays == [2, 3, 4, 5])
        #expect(read.order == [push.id, pull.id, legs.id])
    }

    @Test("Back at the front, edits waiting for a read that failed are made and saved")
    func frontReadsAgain() async throws {
        let session = session()
        try hidePlan()
        session.toggleTrainingDay(3)
        await session.weekPlanLanded()
        try showPlan()
        await session.newDay(weightUnit: .pounds)
        await session.weekPlanLanded()
        #expect(try await relaunch().weekPlan().trainingDays == [2, 3, 4])
    }

    @Test("A workout deleted while its add waits for the plan stays out of the order")
    func deletedWhileWaiting() async throws {
        let session = session()
        try hidePlan()
        session.addToWeek(legs.id)
        await session.weekPlanLanded()
        try showPlan()
        await session.delete(legs.id)
        session.toggleTrainingDay(3)
        await session.weekPlanLanded()
        #expect(session.weekPlan.order == [push.id, pull.id])
        #expect(try await relaunch().weekPlan().order == [push.id, pull.id])
    }

    private func hidePlan() throws {
        try execute("ALTER TABLE ZSTOREDWEEKPLAN RENAME TO HIDDENWEEKPLAN")
    }

    private func showPlan() throws {
        try execute("ALTER TABLE HIDDENWEEKPLAN RENAME TO ZSTOREDWEEKPLAN")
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
