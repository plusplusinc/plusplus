import Testing
@testable import DesignSystem

/// Which look a row's node takes from the rail's inputs: `Rail` takes `current`, `done`, and
/// `isSetHeld` separately, and each row's node shows one of four looks.
@Suite("Rail node look")
struct RailNodeLookTests {
    @Test("The current row's node shows current, done or not, and a held set only there")
    func currentWinsAndHoldsTheSet() {
        for isDone in [false, true] {
            #expect(RailNodeLook(isCurrent: true, isSetHeld: false, isDone: isDone) == .current)
            #expect(RailNodeLook(isCurrent: true, isSetHeld: true, isDone: isDone) == .setHeld)
        }
        for isSetHeld in [false, true] {
            #expect(RailNodeLook(isCurrent: false, isSetHeld: isSetHeld, isDone: true) == .done)
            #expect(RailNodeLook(isCurrent: false, isSetHeld: isSetHeld, isDone: false) == .resting)
        }
    }
}
