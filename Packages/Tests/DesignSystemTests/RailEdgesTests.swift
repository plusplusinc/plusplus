import Foundation
import Testing
@testable import DesignSystem

/// A held row scrolling the list at an edge, worked through the edges' own steps, with no scroll
/// view: where each step goes on from.
@MainActor
@Suite("Rail edges")
struct RailEdgesTests {
    /// Without clearing where the last edge scroll went as edge scrolling starts again, the step
    /// went on from there, and the list jumped back.
    @Test(
        "Edge scrolling started again goes on from where the list is, not where it last went",
    )
    func edgeScrollGoesOnFromTheList() {
        let edges = RailEdges()
        var scrolledTo: [CGFloat] = []
        edges.scroll = ScrollExtent(contentHeight: 3000, containerHeight: 600, scrolledY: 0)
        edges.scrollTo = { scrolledTo.append($0) }
        edges.lift(at: 300) { _, _ in }

        // Into the bottom band: the list scrolls a step down.
        edges.move(to: 590)
        edges.step(by: 1.0 / 60)
        let first = scrolledTo.last ?? 0
        #expect(first > 0)

        // Out of the band, then the list scrolled elsewhere, as a rest's end scrolls it.
        edges.move(to: 300)
        #expect(!edges.isScrolling)
        edges.scroll = ScrollExtent(contentHeight: 3000, containerHeight: 600, scrolledY: 1000)

        // Back into the band: the next step starts from 1000.
        edges.move(to: 590)
        edges.step(by: 1.0 / 60)
        let next = scrolledTo.last ?? 0
        #expect(next > 1000, "from 1000, not from \(first)")
    }
}
