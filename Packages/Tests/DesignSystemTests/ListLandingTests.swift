import CoreGraphics
import DesignSystem
import Testing

/// Where a move lands the list (`listLanding`), from where things are as it begins.
@Suite("List landing")
struct ListLandingTests {
    /// The current row, grown to 190 points, which rests at 60.
    private let leaving = CGRect(x: 0, y: 400, width: 360, height: 190)

    @Test("What is below the row left rises by all it gives back, whatever lies between")
    func below() {
        #expect(listLanding(of: 590, leaving: leaving, restingAt: 60) == 460)
        // A card's edge, with the end of the last card and the gap between before it.
        #expect(listLanding(of: 606, leaving: leaving, restingAt: 60) == 476)
    }

    @Test("What is above the row left stays where it is")
    func above() {
        #expect(listLanding(of: 120, leaving: leaving, restingAt: 60) == 120)
        #expect(listLanding(of: 120, leaving: leaving, restingAt: nil) == 120)
    }

    @Test("The list never lands above its own top")
    func top() {
        #expect(listLanding(of: -8, leaving: leaving, restingAt: 60) == 0)
    }

    @Test("A card lands by its name, until the name is too tall to share the screen with its row")
    func tallHead() {
        #expect(headLands(60, upTo: 220))
        #expect(headLands(220, upTo: 220))
        #expect(!headLands(272, upTo: 220))
    }

    @Test("Below a row whose height at rest isn't known, there is nowhere to land")
    func unknown() {
        #expect(listLanding(of: 590, leaving: leaving, restingAt: nil) == nil)
    }
}
