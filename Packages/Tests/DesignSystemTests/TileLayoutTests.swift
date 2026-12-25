import CoreGraphics
import Testing
@testable import DesignSystem

@Suite("How wide an exercise's tiles are, side by side")
struct TileLayoutTests {
    private func columns(_ needed: [CGFloat], in width: CGFloat) -> [CGFloat]? {
        TileLayout.columns(needed, in: width, spacing: 8)
    }

    @Test("One size where that fits; one needing more takes just that from the others")
    func fits() {
        #expect(columns([90, 150], in: 308) == [150, 150])
        #expect(columns([90, 160], in: 308) == [140, 160])
        #expect(columns([90, 110, 60], in: 316) == [95, 110, 95])
        #expect(columns([140, 160], in: 308) == [140, 160])
    }

    @Test("Nil where they don't all fit in one row")
    func tooWide() {
        #expect(columns([141, 160], in: 308) == nil)
        #expect(columns([], in: 308) == nil)
    }
}
