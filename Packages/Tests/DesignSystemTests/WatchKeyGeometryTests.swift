import SwiftUI
import Testing
@testable import DesignSystem

/// A Watch key's outline from the screen's corners: 57 points on the 49 mm Ultra, 28 on the
/// 40 mm SE, with the key 20 points in from the sides and bottom.
@Suite("Watch key geometry")
@MainActor
struct WatchKeyGeometryTests {
    @Test("On a wide-cornered screen, the bottom corners share the screen's centers")
    func concentric() {
        let key = WatchKeyGeometry(cornerRadius: 57, inset: 20)
        #expect(key.height == 56)
        #expect(key.inset == 20)
        #expect(key.bottomInset == 20)
        #expect(key.bottomRadius == 37)
        #expect(key.radii(.whole) == RectangleCornerRadii(
            topLeading: 13, bottomLeading: 37, bottomTrailing: 37, topTrailing: 13,
        ))
    }

    @Test("On the SE, the bottom corners take the top's radius, and the key sits low")
    func tightCorners() {
        let key = WatchKeyGeometry(cornerRadius: 28, inset: 20)
        #expect(key.height == 44)
        #expect(key.bottomRadius == WatchKeyGeometry.topRadius)
        #expect(key.inset == 20)
        // Clear of the page dots, the lowest 8 points, by 2.
        #expect(key.bottomInset == 10)
    }

    @Test("Corners just wider than the top's are followed, from as far below as beside")
    func justFollowed() {
        let key = WatchKeyGeometry(cornerRadius: 34, inset: 20)
        #expect(key.bottomRadius == 14)
        #expect(key.bottomInset == 20)
    }

    @Test("Split, each key rounds only its own outer bottom corner")
    func split() {
        let key = WatchKeyGeometry(cornerRadius: 57, inset: 20)
        #expect(key.radii(.leading) == RectangleCornerRadii(
            topLeading: 13, bottomLeading: 37, bottomTrailing: 13, topTrailing: 13,
        ))
        #expect(key.radii(.trailing) == RectangleCornerRadii(
            topLeading: 13, bottomLeading: 13, bottomTrailing: 37, topTrailing: 13,
        ))
    }
}
