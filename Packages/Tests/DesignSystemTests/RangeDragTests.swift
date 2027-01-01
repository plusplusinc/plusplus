import Testing
@testable import DesignSystem

@Suite("A drag on a slider with two ends")
struct RangeDragTests {
    /// The range read on a scale of 1 to 5 once a finger down at `touched` is at `current`.
    private func range(
        from start: ClosedRange<Int>,
        touching touched: Double,
        to current: Double,
    ) -> ClosedRange<Int> {
        drag(from: start, touching: touched, to: current).range
    }

    private func drag(
        from start: ClosedRange<Int>,
        touching touched: Double,
        to current: Double,
    ) -> RangeDrag {
        RangeDrag(scale: 1 ... 5, start: start, touched: touched, current: current, grip: 0.25)
    }

    @Test("A finger on an end moves that end alone, by as much as it moves")
    func movesItsEnd() {
        #expect(range(from: 1 ... 5, touching: 1.2, to: 3.3) == 3 ... 5)
        #expect(range(from: 1 ... 5, touching: 4.8, to: 2.9) == 1 ... 3)
        // Down off an end's middle, nothing moves until the finger does.
        #expect(drag(from: 2 ... 4, touching: 2.2, to: 2.2).ends == 2 ... 4)
    }

    @Test("A touch on the bare line brings the nearer end to it")
    func bringsNearerEnd() {
        #expect(range(from: 2 ... 5, touching: 3, to: 3) == 3 ... 5)
        #expect(range(from: 1 ... 3, touching: 5, to: 5) == 1 ... 5)
        #expect(range(from: 3 ... 4, touching: 1, to: 1) == 1 ... 4)
    }

    @Test("An end dragged past the other carries it, and back again leaves it where it was")
    func carries() {
        #expect(range(from: 2 ... 3, touching: 2, to: 5) == 5 ... 5)
        #expect(range(from: 3 ... 4, touching: 4, to: 1) == 1 ... 1)
        #expect(range(from: 2 ... 3, touching: 2, to: 1) == 1 ... 3)
    }

    @Test("With both ends on one number, the way the finger goes says which it has")
    func opensOut() {
        #expect(range(from: 3 ... 3, touching: 3.1, to: 5.1) == 3 ... 5)
        #expect(range(from: 3 ... 3, touching: 3.1, to: 1.1) == 1 ... 3)
        #expect(range(from: 3 ... 3, touching: 3.1, to: 3.1) == 3 ... 3)
    }

    @Test("With both ends on one number, a touch on the bare line brings the end on its side")
    func widens() {
        #expect(range(from: 3 ... 3, touching: 5, to: 5) == 3 ... 5)
        #expect(range(from: 1 ... 1, touching: 4, to: 4) == 1 ... 4)
        #expect(range(from: 3 ... 3, touching: 1, to: 1) == 1 ... 3)
    }

    @Test("Past the scale, an end stays at its last number")
    func staysOnScale() {
        #expect(range(from: 1 ... 5, touching: 5, to: 9) == 1 ... 5)
        #expect(drag(from: 1 ... 5, touching: 1, to: -3).ends == 1 ... 5)
    }
}
