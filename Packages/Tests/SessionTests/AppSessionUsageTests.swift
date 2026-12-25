import Foundation
import Health
import Testing
@testable import Session
@testable import WorkoutStore

/// What the session tells of its use, and when Log asks to share it. What is sent of each, and
/// when, is `UsageSharingTests`'.
@Suite("Usage data from the session")
struct AppSessionUsageTests {
    private let usage = FakeUsage()
    private let fixture: HealthFixture

    init() throws {
        fixture = try HealthFixture()
    }

    /// A session launched over the fixture on a workout of one exercise, everything read as the
    /// app's launch reads it.
    private func launched(
        sends: Bool = true,
    ) async throws -> (session: AppSession, workout: Workout.ID) {
        let exercise = try #require(Exercise.builtIn(id: "barbell-bench-press"))
        let workout = Workout(
            name: "Upper",
            exercises: [WorkoutExercise(exercise: exercise, weightUnit: .pounds)],
        )
        let session = fixture.launched(
            FakeHealth(.unavailable),
            workout: workout,
            usage: sends ? usage : nil,
        )
        session.now = { HealthFixture.at(200) }
        await session.refreshRecent(weightUnit: .pounds)
        await session.refreshLog()
        session.noteOpened()
        return (session, workout.id)
    }

    private func sent(by session: AppSession) async -> [String] {
        await session.usage.sendingEnded()
        return usage.events.map(\.event)
    }

    @Test("The first finish brings the ask, a relaunch keeps it, and nothing is sent meanwhile")
    func firstFinishAsks() async throws {
        let (session, workout) = try await launched()
        #expect(session.usagePrompt == .nothing)
        session.start(on: workout, at: HealthFixture.at(10))
        session.finish(at: HealthFixture.at(70))
        #expect(session.usagePrompt == .offered)
        await session.healthJobsLanded()
        #expect(try await launched().session.usagePrompt == .offered)
        #expect(await sent(by: session).isEmpty)
    }

    @Test("Share thanks in the ask's place and sends that workout, then each start and finish")
    func share() async throws {
        let (session, workout) = try await launched()
        session.start(on: workout, at: HealthFixture.at(10))
        session.finish(at: HealthFixture.at(70))
        await session.shareUsageFromPrompt()
        #expect(session.usagePrompt == .thanks)
        session.usage.endThanks()
        #expect(session.usagePrompt == .nothing)
        #expect(await sent(by: session) == ["workout_started", "workout_finished", "app_opened"])
        #expect(usage.events[1].properties["number"] == .int(1))
        #expect(usage.events[2].properties["workouts_saved"] == .string("1"))
        session.showWorkouts()
        await session.open(workout, weightUnit: .pounds)
        session.start(on: workout, at: HealthFixture.at(100))
        session.finish(at: HealthFixture.at(160))
        #expect(await sent(by: session).suffix(2) == ["workout_started", "workout_finished"])
        #expect(usage.events.last?.properties["number"] == .int(2))
    }

    @Test("The × takes the ask away for good")
    func dismiss() async throws {
        try await fixture.seedFinished(10, 70)
        let (session, _) = try await launched()
        #expect(session.usagePrompt == .offered)
        session.usage.stop()
        #expect(session.usagePrompt == .nothing)
        #expect(try await launched().session.usagePrompt == .nothing)
        #expect(await sent(by: session).isEmpty)
    }

    @Test("Shared from Settings, Log neither asks nor thanks")
    func shareFromSettings() async throws {
        try await fixture.seedFinished(10, 70)
        let (session, _) = try await launched()
        await session.shareUsage()
        #expect(session.usagePrompt == .nothing)
        #expect(session.usage.isShared)
    }

    @Test("A build that can't send never asks")
    func neverAsks() async throws {
        try await fixture.seedFinished(10, 70)
        #expect(try await launched(sends: false).session.usagePrompt == .nothing)
    }
}
