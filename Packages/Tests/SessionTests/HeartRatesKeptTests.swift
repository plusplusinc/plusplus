import Foundation
import Testing
@testable import Session
@testable import WorkoutStore

@Suite("A running workout's heart rate, kept for its graph")
struct HeartRatesKeptTests {
    private let workout = WatchFixture.benchWorkout
    private let start = Date(timeIntervalSinceReferenceDate: 800_000_000)

    private func started() throws -> (session: AppSession, id: UUID) {
        let session = AppSession(workout: workout, store: nil, namer: .muscleGroupsOnly)
        session.start(on: workout.id, at: start)
        return try (session, #require(session.workoutSession?.id))
    }

    private func reading(_ second: Double, _ beats: Double = 120) -> HeartRate {
        HeartRate(beatsPerMinute: beats, at: start.addingTimeInterval(second))
    }

    @Test("Kept in order once each; none from before the workout, nor another's")
    func keeps() throws {
        let (session, id) = try started()
        for second in [10.0, 20, 15, 20, -60] {
            session.take(reading(second), for: id)
        }
        session.take(reading(30), for: UUID())
        #expect(session.heartRates == [reading(10), reading(15), reading(20)])
        // The late one is not the newest.
        #expect(session.heartRate == reading(20))
    }

    @Test("The Live Activity hears of each newest reading, the Watch's link and the store of none")
    func tellsOnlyTheActivity() throws {
        let (session, id) = try started()
        var heard: [HeartRate?] = []
        var changes = 0
        session.followHeartRate { heard.append(session.heartRate) }
        session.onWorkoutChange.append { _ in changes += 1 }
        for second in [10.0, 20, 15] {
            session.take(reading(second), for: id)
        }
        session.take(reading(30), for: UUID())
        #expect(heard == [reading(10), reading(20)])
        #expect(changes == 0)
    }

    @Test("Finished or discarded, the readings go")
    func forgets() throws {
        for isDiscarded in [false, true] {
            let (session, id) = try started()
            session.take(reading(10), for: id)
            if isDiscarded {
                session.change(.discard(id))
            } else {
                var ended = try #require(session.workoutSession)
                ended.endedAt = start.addingTimeInterval(60)
                session.change(.save(ended))
            }
            #expect(session.heartRates.isEmpty)
        }
    }

    @Test("Finished, what the phone had heard goes to its page, apart from the Watch's own")
    func heardByTheFinish() throws {
        let (session, id) = try started()
        session.take(reading(10), for: id)
        session.finish(at: start.addingTimeInterval(60))
        #expect(session.finished?.heardHeartRates == [reading(10)])
        #expect(session.finished?.heartRates == [])
    }

    @Test("Apple Health fills only what the phone missed, in order, of this workout alone")
    func fills() async throws {
        let fixture = try HealthFixture()
        let health = FakeHealth(.on)
        let session = fixture.launched(health, workout: workout)
        session.start(on: session.current.id, at: start)
        let id = try #require(session.workoutSession?.id)
        for second in [100.0, 105] {
            session.take(reading(second), for: id)
        }
        // Before the start, missed, beside the phone's own, missed, and after now.
        health.heartRates.withLock {
            $0 = [-30.0, 40, 102, 110, 160, 500].map { reading($0, 90) }
        }
        await session.fillHeartRates(at: start.addingTimeInterval(200))
        await session.fillHeartRates(at: start.addingTimeInterval(200))
        #expect(session.heartRates
            == [reading(40, 90), reading(100), reading(105), reading(160, 90)])
    }

    @Test("Never asks Apple Health for heart rate, nor reads it before the person was asked")
    func neverAsks() async throws {
        let fixture = try HealthFixture()
        let health = FakeHealth(.on)
        health.asksForHeartRate.withLock { $0 = true }
        health.heartRates.withLock { $0 = [reading(40)] }
        let session = fixture.launched(health, workout: workout)
        session.health.noteWatchHeartRate()
        session.start(on: session.current.id, at: start)
        await session.fillHeartRates(at: start.addingTimeInterval(200))
        #expect(session.heartRates.isEmpty)
        #expect(health.asksForHeartRate.withLock { $0 })
        #expect(health.heartRateReads.withLock { $0.isEmpty })
    }
}
