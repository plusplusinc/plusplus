import Foundation
import Testing
@testable import DesignSystem

/// Where a list scrolls to show a stretch of its content whole, as Routine's does for an added
/// row's place: content 1000 tall in a container 400 tall.
@Suite("Scrolling a stretch of content into sight")
struct ScrollExtentTests {
    private func extent(at scrolledY: CGFloat) -> ScrollExtent {
        ScrollExtent(contentHeight: 1000, containerHeight: 400, scrolledY: scrolledY)
    }

    @Test("A stretch in sight moves nothing; one below or above comes just into sight")
    func nearest() {
        #expect(extent(at: 100).scrolledY(showing: 200, to: 300) == 100)
        // Below: its bottom at the container's foot.
        #expect(extent(at: 0).scrolledY(showing: 500, to: 600) == 200)
        // Above: its top at the container's top.
        #expect(extent(at: 500).scrolledY(showing: 200, to: 300) == 200)
    }

    @Test("A stretch taller than the container shows from its top")
    func tallerShowsTop() {
        #expect(extent(at: 0).scrolledY(showing: 300, to: 800) == 300)
    }

    @Test("Content shorter than its container counts as pulled past its end, as it bounces")
    func shortContentIsPulled() {
        let isPulled = { scrolledY in
            ScrollExtent(contentHeight: 200, containerHeight: 400, scrolledY: scrolledY)
                .isPulledPastEnd
        }
        #expect(isPulled(30))
        #expect(!isPulled(0))
        #expect(!isPulled(-30))
    }

    @Test("A stretch past the content's end now goes only as far as the end")
    func pastEndStopsAtEnd() {
        #expect(extent(at: 0).scrolledY(showing: 1000, to: 1100) == 600)
    }
}
