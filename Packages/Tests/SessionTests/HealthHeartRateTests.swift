import Foundation
import Testing
@testable import Health
@testable import Session
@testable import WorkoutStore

@Suite("A workout's heart rate from Apple Health")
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
}
