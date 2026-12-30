import Testing
@testable import DesignSystem

/// A value held in a sheet while its ruler moves (`RulerHold`), and when a ruler follows a value
/// changed from outside (`RulerMotion.follows`).
@Suite("Ruler hold")
struct RulerHoldTests {
    @Test("At rest a change is written at once and nothing is held")
    func restingWritesAtOnce() {
        var hold = RulerHold<Int>()
        #expect(hold.change(5, stored: 1) == 5)
        #expect(hold.shown(1) == 1)
    }

    @Test("A drag is held, shown, written at the lift and at rest, then let go")
    func dragHeldUntilRest() {
        var hold = RulerHold<Int>()
        #expect(hold.move(.dragging) == nil)
        #expect(hold.change(2, stored: 1) == nil)
        #expect(hold.change(3, stored: 1) == nil)
        #expect(hold.shown(1) == 3)
        let lifted = hold.move(.coasting)
        #expect(lifted?.from == 1)
        #expect(lifted?.to == 3)
        // Written at the lift, the stored value is 3, where the coast's edit starts.
        #expect(hold.change(4, stored: 3) == nil)
        let rested = hold.move(.resting)
        #expect(rested?.from == 3)
        #expect(rested?.to == 4)
        #expect(!hold.isMoving)
        #expect(hold.shown(4) == 4)
        #expect(hold.move(.resting) == nil)
    }

    @Test("A flick back to where the drag began, after the lift wrote another value, is a change")
    func flickBackToTheStartIsAChange() {
        var hold = RulerHold<Int>()
        _ = hold.move(.dragging)
        _ = hold.change(60, stored: 45)
        _ = hold.move(.coasting)
        _ = hold.change(45, stored: 60)
        let rested = hold.move(.resting)
        #expect(rested?.from == 60)
        #expect(rested?.to == 45)
    }

    @Test("Taken mid-flick, what is held is let go while the ruler still moves")
    func takeLetsGoMidFlick() {
        var hold = RulerHold<Int>()
        _ = hold.move(.dragging)
        _ = hold.change(2, stored: 1)
        _ = hold.move(.coasting)
        _ = hold.change(3, stored: 2)
        #expect(hold.take()?.to == 3)
        #expect(hold.shown(4) == 4)
        #expect(hold.isMoving)
        #expect(hold.move(.resting) == nil)
    }

    @Test("A drag that changed nothing writes nothing")
    func emptyDragWritesNothing() {
        var hold = RulerHold<Int>()
        _ = hold.move(.dragging)
        #expect(hold.move(.coasting) == nil)
        #expect(hold.move(.resting) == nil)
    }

    /// The view behind the sheet redraws a frame after a write, so the sheet reads the old value
    /// once more. Shown to the ruler, it read as a − / + tapped mid-flick and ended every flick.
    @Test("What was written shows until the stored value changes, at the lift and at rest")
    func writtenShowsUntilItLands() {
        var hold = RulerHold<Int>()
        _ = hold.move(.dragging)
        _ = hold.change(120, stored: 35)
        _ = hold.move(.coasting)
        hold.wrote(120, over: 35)
        #expect(hold.current(35) == 120)
        hold.landed()
        _ = hold.change(200, stored: 120)
        _ = hold.move(.resting)
        hold.wrote(200, over: 120)
        #expect(hold.shown(120) == 200)
        // Once it lands, the stored value is shown whatever it is, the one from before included.
        hold.landed()
        #expect(hold.shown(120) == 120)
    }

    @Test("A stored value changed meanwhile, and a step at rest, show over what was written")
    func newerValuesShow() {
        var hold = RulerHold<Int>()
        hold.wrote(120, over: 35)
        #expect(hold.current(60) == 60)
        #expect(hold.change(35, stored: 120) == 35)
        #expect(hold.shown(35) == 35)
    }

    @Test("A value from outside moves the ruler at rest and mid-flick, never under the finger")
    func followsOutsideValues() {
        #expect(RulerMotion.resting.follows(50, written: 45))
        // A − or + tapped mid-flick: not what the ruler wrote, so the flick ends there.
        #expect(RulerMotion.coasting.follows(50, written: 45))
        // The flick's own tick coming back.
        #expect(!RulerMotion.coasting.follows(45, written: 45))
        #expect(!RulerMotion.dragging.follows(50, written: 45))
    }
}
