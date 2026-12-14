import CoreGraphics
import Testing
@testable import DesignSystem

/// A filter's sheet keeps offering full height through the drag that takes it there. The
/// readings are the ones the Equipment sheet gave at the AX3 text size: 485 pt of chips in
/// 356 pt at half height, which grows under the finger before the detent changes.
@Suite("Sheet overflow")
struct SheetOverflowTests {
    @Test("Content that fits at half height is never offered full height")
    func fits() {
        var overflow = SheetOverflow()
        overflow.read(.init(content: 300, room: 356), atMedium: true)
        #expect(!overflow.offersLarge)
    }

    @Test("Content too tall for half height is offered full height")
    func overflows() {
        var overflow = SheetOverflow()
        overflow.read(.init(content: 485, room: 356), atMedium: true)
        #expect(overflow.offersLarge)
    }

    @Test("Room growing mid-drag, the detent still half height, keeps full height on offer")
    func keepsThroughTheDrag() {
        var overflow = SheetOverflow()
        overflow.read(.init(content: 485, room: 356), atMedium: true)
        overflow.read(.init(content: 485, room: 500), atMedium: true)
        overflow.read(.init(content: 485, room: 638), atMedium: true)
        #expect(overflow.offersLarge)
        overflow.read(.init(content: 485, room: 638), atMedium: false)
        #expect(overflow.offersLarge)
    }

    @Test("Content of a new height is measured afresh, at half height only")
    func newContent() {
        var overflow = SheetOverflow()
        overflow.read(.init(content: 485, room: 356), atMedium: true)
        overflow.read(.init(content: 300, room: 638), atMedium: false)
        #expect(!overflow.offersLarge)
        overflow.read(.init(content: 700, room: 638), atMedium: false)
        #expect(!overflow.offersLarge, "Read at full height, which says nothing of half")
        overflow.read(.init(content: 700, room: 356), atMedium: true)
        #expect(overflow.offersLarge)
    }
}
