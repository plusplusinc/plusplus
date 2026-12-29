import Testing
@testable import DesignSystem

@Suite("A chart zoomed by a pinch")
struct ChartWindowTests {
    private let least = 1.0 / 60

    private func isNear(_ one: Double, _ other: Double) -> Bool {
        abs(one - other) < 0.000_001
    }

    @Test("What was between the fingers stays there, as they part and as they move")
    func held() {
        let window = ChartWindow.whole.pinched(by: 4, across: 0.5, from: 0.5, least: least)
        #expect(isNear(window.width, 0.25))
        #expect(isNear(window.place(across: 0.5), 0.5))
        let moved = ChartWindow(0.4 ... 0.6).pinched(by: 2, across: 0.3, from: 0.7, least: least)
        #expect(isNear(moved.width, 0.1))
        #expect(isNear(moved.place(across: 0.3), 0.54))
    }

    @Test("Pinched out past all of it, it gives a little, and goes back to all of it")
    func out() {
        let little = ChartWindow.whole.pinched(by: 0.8, across: 0.5, from: 0.5, least: least)
        let more = ChartWindow.whole.pinched(by: 0.1, across: 0.5, from: 0.5, least: least)
        #expect(little.width > 1 && little.width < more.width && more.width < 1.16)
        #expect(isNear(more.lower + more.upper, 1))
        #expect(more.settled(least: least) == .whole)
        #expect(ChartWindow(0.02 ... 0.99).settled(least: least) == .whole)
    }

    @Test("Pinched in past the least, it gives a little, and goes back to that about its middle")
    func into() {
        let window = ChartWindow(0.4 ... 0.5).pinched(by: 100, across: 0.5, from: 0.5, least: least)
        #expect(least / 1.16 < window.width && window.width < least)
        let settled = window.settled(least: least)
        #expect(isNear(settled.width, least))
        #expect(isNear(settled.place(across: 0.5), 0.45))
    }

    @Test("Dragged past an end, it gives a little, and goes back to it")
    func ends() {
        let start = ChartWindow(0 ... 0.2).pinched(by: 1, across: 0.9, from: 0.1, least: least)
        #expect(start.lower > -0.03 && start.lower < 0)
        #expect(start.settled(least: least) == ChartWindow(0 ... 0.2))
        let end = ChartWindow(0.8 ... 1).pinched(by: 1, across: 0.1, from: 0.9, least: least)
        #expect(end.upper > 1 && end.upper < 1.03)
        #expect(isNear(end.settled(least: least).upper, 1))
    }

    @Test("Moved along, it stops at the ends")
    func moves() {
        let window = ChartWindow(0.4 ... 0.6)
        #expect(isNear(window.moved(by: 0.5).lower, 0.5))
        #expect(isNear(window.moved(by: 9).upper, 1))
        #expect(isNear(window.moved(by: -9).lower, 0))
        #expect(isNear(window.moved(by: -9).width, 0.2))
        #expect(ChartWindow.whole.moved(by: 1) == .whole)
    }
}
