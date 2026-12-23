import Foundation
import Health
import SwiftData
import Testing
@testable import Session
@testable import WorkoutStore

/// The Watch's sets heard after the phone's Finish join the finished workout as if heard in
/// time: Apple Health's type included.
@MainActor
@Suite("App session, the Watch's sets joined late")
struct AppSessionJoinTests {
    @Test("Sets joined late set the workout's Health type from all its sets")
    func joinedSetsSetHealthType() async throws {
        let fixture = try HealthFixture()
        let health = FakeHealth(.on, store: fixture.store())
        let workout = WatchFixture.pushDayWorkout
        let session = fixture.launched(health, workout: workout)
        await session.refreshLog()
        let start = Date.now.addingTimeInterval(-300)
        session.start(on: workout.id, at: start)
        session.landOnFirstSet(at: start)
        session.log(PlannedSet(row: workout.exercises[0].id, round: 1, side: nil), at: start + 10)
        session.finish(at: start + 200)
        await session.writesLanded()
        let finished = try #require(session.log?.workoutSessions.last)
        // A barbell alone holds a weight.
        #expect(finished.healthActivity == .traditionalStrength)

        // A push-up and a pull-up on the wrist: two of three exercises with no weight.
        let late = [1, 2].map { index in
            LinkAction(
                seq: index,
                at: start + 60 * Double(index),
                action: .log(PlannedSet(row: workout.exercises[index].id, round: 1, side: nil)),
            )
        }
        let joined = await session.join(late, to: finished)
        #expect(joined?.healthActivity == .functionalStrength)
        await session.healthJobsLanded()
        let stored = try await fixture.store().finishedWorkoutSessions().first
        #expect(stored?.healthActivity == .functionalStrength)
    }

    @Test("A late pause whose write failed leaves Log as stored, so its resend owes Health again")
    func failedJoinLeavesLogAsStored() async throws {
        let folder = URL.temporaryDirectory.appending(path: UUID().uuidString)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        let url = folder.appending(path: "PlusPlus.store")
        let start = Date(timeIntervalSinceReferenceDate: 820_000_000)
        let finished = WorkoutSession(workoutID: UUID(), workoutName: "Upper", startedAt: start)
            .finishing(at: start + 600)
        try await Store(modelContainer: ModelContainer(
            for: Store.schema,
            configurations: ModelConfiguration(schema: Store.schema, url: url),
        )).save(finished)
        // The same file opened read-only: its reads work, and its saves throw.
        let readOnly = try ModelContainer(
            for: Store.schema,
            configurations: ModelConfiguration(schema: Store.schema, url: url, allowsSave: false),
        )
        let session = AppSession(
            workout: Workout(),
            store: Store(modelContainer: readOnly),
            namer: .muscleGroupsOnly,
        )
        await session.refreshLog()
        let pause = LinkAction(seq: 1, at: start + 200, action: .pause)
        #expect(await session.join([pause], to: finished) == nil)
        // What the Watch's resend joins to: the workout as stored, so its time changes again.
        #expect(session.log?.workoutSession(id: finished.id) == finished)
    }
}
