import CoreGraphics
import Testing
@testable import DesignSystem

/// What follows from where a drawer is and how far open it is drawn: whether it shows, and how
/// far aside the screen is.
@Suite("Drawer phase")
struct DrawerPhaseTests {
    private static let closing = DrawerPhase.side(open: false)
    private static let opening = DrawerPhase.side(open: true)

    @Test("An opening drawer shows from its first frame, still drawn shut", arguments: [
        false, true,
    ])
    func openingShowsAtOnce(reduceMotion: Bool) {
        #expect(Self.opening.showsDrawer(drawn: 0, reduceMotion: reduceMotion))
    }

    /// An animation's completion that ran before the first frame took the drawer out as the close
    /// began.
    @Test("A closing drawer shows until the screen is over it, and closed, it's gone")
    func closingShowsUntilCovered() {
        for drawn in [1, 0.5, 0.05] {
            #expect(Self.closing.showsDrawer(drawn: drawn, reduceMotion: false), "At \(drawn)")
        }
        #expect(!Self.closing.showsDrawer(drawn: 0, reduceMotion: false))
    }

    /// What the drawer holds starts `Spacing.sm` from the edge.
    @Test("A closing drawer leaves with less uncovered than its margin, on the widest iPhone")
    func leavesWithinItsMargin() {
        #expect(DrawerPhase.uncovered * (440 - DrawerMetrics.sliver) < Spacing.sm)
    }

    @Test("The drawer leaves where the closing spring is after its duration")
    func leavesAtTheSpringsDuration() {
        let spring = DrawerMetrics.slide
        let left = 1 - spring.value(target: CGFloat(1), time: spring.duration)
        #expect(abs(left - DrawerPhase.uncovered) < 0.0005, "The spring has \(left) left")
    }

    @Test("A drawer under a finger shows however little it is open")
    func heldShows() {
        let held = DrawerPhase.held(progress: 0, start: 0, side: false)
        #expect(held.showsDrawer(drawn: 0, reduceMotion: false))
    }

    @Test("With Reduce Motion the screen is aside for the whole fade, either way, never between")
    func reduceMotionNeverSlides() {
        for drawn in [0, 0.01, 0.5, 1] {
            #expect(Self.opening.slide(drawn: drawn, reduceMotion: true) == 1, "In, at \(drawn)")
        }
        for drawn in [1, 0.5, 0.01] {
            #expect(Self.closing.slide(drawn: drawn, reduceMotion: true) == 1, "Out, at \(drawn)")
        }
        #expect(Self.closing.slide(drawn: 0, reduceMotion: true) == 0)
    }

    /// The haptic plays as it changes.
    @Test("A finger leaves the drawer's side as it was until it lets go")
    func heldKeepsItsSide() {
        for side in [false, true] {
            #expect(DrawerPhase.held(progress: 0.5, start: 0.2, side: side).isOpen == side)
        }
    }
}
