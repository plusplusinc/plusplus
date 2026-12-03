import Testing
@testable import DesignSystem

/// Where Routine's page caps its Workouts card: all it needs while that fits, else what the rest
/// of the page leaves, unless that is under the least, where the page scrolls instead.
@Suite("Capping a column's one view")
struct CappedStackTests {
    @Test("A view that fits beside the rest is as tall as it needs")
    func fits() {
        #expect(CappedStack.cappedHeight(needs: 300, others: 200, height: 700, minimum: 150) == 300)
    }

    @Test("A view that doesn't fit gets what the rest leaves, so the column fills the height")
    func capped() {
        #expect(CappedStack.cappedHeight(needs: 900, others: 200, height: 700, minimum: 150) == 500)
    }

    @Test("Where the rest would leave it under the least, it isn't capped, and the column scrolls")
    func tooLittleLeft() {
        #expect(CappedStack.cappedHeight(needs: 900, others: 600, height: 700, minimum: 150) == 900)
    }

    @Test("Before the height is known, nothing is capped")
    func noHeightYet() {
        #expect(CappedStack.cappedHeight(needs: 900, others: 200, height: 0, minimum: 150) == 900)
    }
}
