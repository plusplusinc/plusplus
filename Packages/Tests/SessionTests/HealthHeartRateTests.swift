import Foundation
import Testing
@testable import Health
@testable import Session
@testable import WorkoutStore

@Suite("A finished workout's heart rate from Apple Health")
struct HealthHeartRateTests {
    private static let window = DateInterval(start: HealthFixture.at(100), duration: 60)

    private func reading(_ second: Double, _ beats: Double) -> HeartRate {
        HeartRate(beatsPerMinute: beats, at: HealthFixture.at(second))
    }

    /// What `source` recorded: a rate from a second on, held for `length`.
    private struct Taken {
        let source: String
        let beats: Double
        let start: Double
        let length: Double

        init(_ source: String, _ beats: Double, _ start: Double, _ length: Double = 0) {
            (self.source, self.beats) = (source, beats)
            (self.start, self.length) = (start, length)
        }
    }

    private func sources(_ taken: [Taken]) -> [HeartRate] {
        var sources = HeartRateSources()
        for each in taken {
            sources.take(
                each.beats,
                over: DateInterval(start: HealthFixture.at(each.start), duration: each.length),
                from: each.source,
                in: Self.window,
            )
        }
        return sources.fullest
    }

    @Test("Of several sources over the same time, only the one with the most, in order")
    func oneSource() {
        let read = sources([
            Taken("watch", 122, 110), Taken("strap", 90, 105), Taken("watch", 120, 105),
            Taken("strap", 91, 110), Taken("watch", 124, 115),
        ])
        #expect(read == [reading(105, 120), reading(110, 122), reading(115, 124)])
        #expect(sources([]).isEmpty)
        // As many of each: the same one, whichever came first.
        let tied = [Taken("b", 90.0, 105.0), Taken("a", 120.0, 105.0)]
        #expect(sources(tied) == [reading(105, 120)])
        #expect(sources(tied.reversed()) == [reading(105, 120)])
    }

    @Test("Readings outside the workout are left out, and don't choose the source")
    func window() {
        let read = sources([
            Taken("strap", 90, 80), Taken("strap", 90, 85), Taken("strap", 90, 200),
            Taken("watch", 120, 100), Taken("watch", 121, 160),
        ])
        #expect(read == [reading(100, 120), reading(160, 121)])
    }

    @Test("Readings Health merged into one count for all their time, inside the workout")
    func merged() {
        #expect(sources([Taken("watch", 80, 90, 22)])
            == [reading(100, 80), reading(105, 80), reading(110, 80)])
    }

    @Test("A rate held over a minute is one reading, at its middle")
    func longSample() {
        #expect(sources([Taken("app", 90, 80, 61)]) == [reading(120.5, 90)])
    }

    @Test(
        "Another app's one sample outvotes no Watch's readings, however long it was held",
        arguments: [30.0, 59.9, 60, 600],
    )
    func oneSampleIsOneVote(length: Double) {
        let read = sources([
            Taken("app", 90, 100, length), Taken("watch", 120, 105), Taken("watch", 124, 150),
        ])
        #expect(read == [reading(105, 120), reading(150, 124)])
    }

    @Test(
        "Offered only once a Watch sent some, saving was asked about, and reading wasn't",
        arguments: [
            (HealthAccess.on, true, true, true),
            (.off, true, true, true),
            (.on, false, true, false),
            (.on, true, false, false),
            (.notAsked, true, true, false),
            (.unavailable, true, true, false),
        ],
    )
    func offered(access: HealthAccess, hasWatch: Bool, asks: Bool, offers: Bool) async throws {
        let fixture = try HealthFixture()
        let health = FakeHealth(access)
        health.asksForHeartRate.withLock { $0 = asks }
        let session = fixture.launched(health)
        let finished = try await fixture.seedFinished(100, 160)
        if hasWatch {
            session.health.noteWatchHeartRate()
        }
        // Kept on the phone: a later launch still knows.
        let read = await fixture.launched(health).healthHeartRate(of: finished)
        #expect(read == (offers ? .offers : .nothing))
        // Not asked by itself, and not read while it isn't allowed.
        #expect(health.asksForHeartRate.withLock { $0 } == asks)
        #expect(health.heartRateReads
            .withLock { $0.count } == (asks || access == .unavailable ? 0 : 1))
    }

    @Test("Asked, it reads the workout start to end; none, or a no, or a failure shows nothing")
    func readsOnceAsked() async throws {
        let fixture = try HealthFixture()
        let health = FakeHealth(.on)
        health.asksForHeartRate.withLock { $0 = true }
        let session = fixture.launched(health)
        session.health.noteWatchHeartRate()
        let finished = try await fixture.seedFinished(100, 160)
        #expect(await session.healthHeartRate(of: finished) == .offers)

        await session.askForHeartRate()
        #expect(await session.healthHeartRate(of: finished) == .nothing)
        let readings = [reading(105, 120), reading(110, 122)]
        health.heartRates.withLock { $0 = readings }
        #expect(await session.healthHeartRate(of: finished) == .readings(readings))
        #expect(health.heartRateReads.withLock { $0 } == [Self.window, Self.window])
        health.heartRates.withLock { $0 = nil }
        #expect(await session.healthHeartRate(of: finished) == .nothing)
    }

    @Test("A heart rate for no workout here is no sign of a Watch to ask for")
    func strayReading() throws {
        let fixture = try HealthFixture()
        let session = fixture.launched(FakeHealth(.on))
        session.take([reading(105, 120)], of: UUID())
        session.take(reading(105, 120), for: UUID())
        #expect(!fixture.defaults.bool(forKey: HealthSaving.watchHeartRateKey))
    }
}
