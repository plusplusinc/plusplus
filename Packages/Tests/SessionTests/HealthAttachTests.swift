import Foundation
import Health
import Testing
@testable import Session
@testable import WorkoutStore

/// Heart rate attached to the workouts saved to Apple Health: what Health has at the save goes
/// with it, what comes later replaces the workout once, and there is only ever one of it.
@Suite("Apple Health heart rate attached")
struct HealthAttachTests {
    private let fixture: HealthFixture
    /// Ten minutes that ended a minute ago, so what comes for it is still waited on.
    private let start = Date.now.timeIntervalSinceReferenceDate - 660
    private var end: Double {
        start + 600
    }

    init() throws {
        fixture = try HealthFixture()
    }

    /// Readings a minute apart from the start through `minutes`.
    private func readings(through minutes: Int) -> [HeartRate] {
        (0 ... minutes).map {
            HeartRate(beatsPerMinute: 120, at: HealthFixture.at(start + Double($0) * 60))
        }
    }

    /// How many readings each save attached, in order.
    private func attached(_ health: FakeHealth) -> [Int] {
        health.attached.withLock { $0.map(\.count) }
    }

    private func copies(of finished: WorkoutSession, _ health: FakeHealth) -> Int? {
        health.copies.withLock { $0[finished.id] }
    }

    @Test("Heart rate there at the save goes with it, and the workout isn't saved again")
    func attachedAtSave() async throws {
        let finished = try await fixture.seedFinished(start, end)
        let health = FakeHealth(.on)
        health.heartRates.withLock { $0 = readings(through: 10) }
        let session = fixture.launched(health)
        await session.caughtUpHealth()
        await session.caughtUpHealth()
        #expect(attached(health) == [11])
        #expect(copies(of: finished, health) == 1)
        #expect(session.health.heartRateWaits.isEmpty)
    }

    @Test(
        "With no heart rate, or none it can read, a workout saves once and stays as it is",
        arguments: [[], nil] as [[HeartRate]?],
    )
    func savedWithout(heartRates: [HeartRate]?) async throws {
        let finished = try await fixture.seedFinished(start, end)
        let health = FakeHealth(.on)
        health.heartRates.withLock { $0 = heartRates }
        await fixture.launched(health).caughtUpHealth()
        await fixture.launched(health).caughtUpHealth()
        #expect(attached(health) == [0])
        #expect(copies(of: finished, health) == 1)
        #expect(try await fixture.store().owedToHealth().isEmpty)
    }

    @Test("Health refusing the heart rate, the workout still saves, without it, one in Health")
    func refusedSavesWithout() async throws {
        let finished = try await fixture.seedFinished(start, end)
        let health = FakeHealth(.on)
        health.heartRates.withLock { $0 = readings(through: 10) }
        health.refusesHeartRate.withLock { $0 = true }
        let session = fixture.launched(health)
        for _ in 0 ..< 4 {
            await session.caughtUpHealth()
            #expect(copies(of: finished, health) == 1)
        }
        // Tried once more, as readings that came late are, then left alone.
        #expect(attached(health) == [0, 0])
        #expect(try await fixture.store().owedToHealth().isEmpty)
    }

    @Test("Not allowed to attach, workouts still save, once; allowed that day, theirs goes on")
    func allowedLater() async throws {
        let finished = try await fixture.seedFinished(start, end)
        let health = FakeHealth(.on)
        health.heartRates.withLock { $0 = readings(through: 10) }
        health.attachesHeartRate.withLock { $0 = false }
        let session = fixture.launched(health)
        await session.caughtUpHealth()
        await session.caughtUpHealth()
        #expect(session.health.access == .on)
        #expect(attached(health) == [0])
        health.attachesHeartRate.withLock { $0 = true }
        await session.caughtUpHealth()
        #expect(attached(health) == [0, 11])
        #expect(copies(of: finished, health) == 1)
    }

    @Test(
        "Heart rate that comes after the save replaces the workout once, relaunched or not",
        arguments: [0, 5],
    )
    func lateReplacesOnce(minutesAtSave: Int) async throws {
        let finished = try await fixture.seedFinished(start, end)
        let health = FakeHealth(.on)
        let early = minutesAtSave == 0 ? [] : readings(through: minutesAtSave)
        health.heartRates.withLock { $0 = early }
        await fixture.launched(health).caughtUpHealth()
        // Some more, still short of the end: the rest may be on its way.
        health.heartRates.withLock { $0 = readings(through: 7) }
        await fixture.launched(health).caughtUpHealth()
        #expect(attached(health) == [early.count])
        health.heartRates.withLock { $0 = readings(through: 10) }
        let session = fixture.launched(health)
        await session.caughtUpHealth()
        #expect(attached(health) == [early.count, 11])
        await session.caughtUpHealth()
        await fixture.launched(health).caughtUpHealth()
        #expect(attached(health) == [early.count, 11])
        #expect(copies(of: finished, health) == 1)
        #expect(try await fixture.store().owedToHealth().isEmpty)
    }

    @Test("Readings that stop short are settled for an hour after the end, only if they are more")
    func settlesForShort() {
        let end = HealthFixture.at(600)
        let settled = end.addingTimeInterval(HeartRateWait.settles)
        func isWorth(_ last: Double, savedThrough: Double?, at now: Date) -> Bool {
            HeartRateWait(
                id: UUID(),
                start: HealthFixture.at(0),
                end: end,
                savedThrough: savedThrough.map(HealthFixture.at),
            ).isWorthSavingAgain(for: HealthFixture.at(last), at: now)
        }
        #expect(!isWorth(300, savedThrough: nil, at: end))
        #expect(isWorth(300, savedThrough: nil, at: settled))
        #expect(isWorth(300, savedThrough: 100, at: settled))
        #expect(!isWorth(300, savedThrough: 300, at: settled))
    }

    @Test("A replacement cut off partway, or refused, ends with one workout, its heart rate on it")
    func replacementCutOff() async throws {
        let finished = try await fixture.seedFinished(start, end)
        let health = FakeHealth(.on)
        await fixture.launched(health).caughtUpHealth()
        health.heartRates.withLock { $0 = readings(through: 10) }
        // Killed with the store told and the list not.
        try await fixture.store().oweHealth(finished.id)
        // Then the save fails, the first already removed.
        health.fails.withLock { $0 = [finished.id] }
        await fixture.launched(health).caughtUpHealth()
        #expect(try await fixture.store().owedToHealth().map(\.id) == [finished.id])
        health.fails.withLock { $0 = [] }
        await fixture.launched(health).caughtUpHealth()
        await fixture.launched(health).caughtUpHealth()
        #expect(attached(health) == [0, 11])
        #expect(copies(of: finished, health) == 1)
    }

    @Test("A workout is given up a day after its end, and one older than that never waits")
    func givenUpAfterADay() async throws {
        let recent = try await fixture.seedFinished(start, end)
        try await fixture.seedFinished(100, 700)
        let health = FakeHealth(.on)
        let session = fixture.launched(health)
        await session.caughtUpHealth()
        #expect(session.health.heartRateWaits.map(\.id) == [recent.id])
        health.heartRates.withLock { $0 = readings(through: 10) }
        let dayAfter = HealthFixture.at(end).addingTimeInterval(HeartRateWait.limit)
        #expect(await session.health.heartRatesArrived(at: dayAfter).isEmpty)
        #expect(session.health.heartRateWaits.isEmpty)
    }

    @Test("Deleted from Log while it waits, a workout leaves Health and never comes back")
    func deletedWhileWaiting() async throws {
        let deleted = try await fixture.seedFinished(start, end)
        let health = FakeHealth(.on)
        let session = fixture.launched(health)
        await session.caughtUpHealth()
        await session.refreshLog()
        health.heartRates.withLock { $0 = readings(through: 10) }
        await session.deleteWorkoutSession(deleted.id)
        await session.healthJobsLanded()
        await fixture.launched(health).caughtUpHealth()
        #expect(attached(health) == [0])
        #expect(copies(of: deleted, health) == nil)
        #expect(session.health.heartRateWaits.isEmpty)
    }
}
