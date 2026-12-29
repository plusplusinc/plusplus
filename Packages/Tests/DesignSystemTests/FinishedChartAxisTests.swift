import CoreGraphics
import Testing
@testable import DesignSystem

@Suite("Where a finished workout's heart rate labels go")
struct FinishedChartAxisTests {
    private func spread(_ places: [CGFloat]) -> [CGFloat] {
        FinishedChartAxis.spread(places, apart: 15, in: 7 ... 107)
    }

    @Test("Labels clear of one another are at their lines")
    func clear() {
        #expect(spread([10, 50, 90]) == [10, 50, 90])
        #expect(spread([]) == [])
    }

    @Test("Two too near part evenly, and the third stays")
    func near() {
        #expect(spread([40, 45, 90]) == [35, 50, 90])
    }

    @Test("All at one level are around it, in order")
    func same() {
        #expect(spread([50, 50, 50]) == [35, 50, 65])
    }

    @Test("None goes past an end, and those there keep apart")
    func edges() {
        #expect(spread([8, 8, 60]) == [7, 22, 60])
        #expect(spread([100, 106, 107]) == [77, 92, 107])
    }

    private func part(high: FinishedChart.Moment?, low: FinishedChart.Moment?) -> [HeartRateLevel] {
        FinishedChart.Part(exercise: 0, name: "", bands: [], high: high, low: low).levels(
            on: HeartRateTrace(
                runs: [[.init(x: 0, y: 0), .init(x: 0.4, y: 0.8)], [.init(x: 0.6, y: 0.5)]],
                lines: [],
                figures: [],
                range: 100 ... 200,
                spoken: "",
            ),
        )
    }

    @Test("An exercise's own lines stop on the heart rate's, where it was read")
    func ends() {
        let levels = part(high: .init(beats: 180, at: 0.4), low: .init(beats: 120, at: 0.1))
        #expect(levels.map(\.kind) == [.high, .low])
        #expect(levels.map(\.end) == [0.4, 0.1])
        #expect(levels.map(\.level) == [0.8, 0.2])
    }

    @Test("One read once has one line, and one not read none")
    func fewer() {
        let once = FinishedChart.Moment(beats: 150, at: 0.6)
        #expect(part(high: once, low: once).map(\.kind) == [.high])
        #expect(part(high: nil, low: nil).isEmpty)
    }
}
