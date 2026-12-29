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
}
