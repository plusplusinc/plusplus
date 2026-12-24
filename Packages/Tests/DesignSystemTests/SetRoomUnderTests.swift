import CoreGraphics
import Testing
@testable import DesignSystem

/// What follows the set, "next rest 0:06", on its line under the figures where the sets are
/// labeled (`SetRoom.underGoing(_:rest:)`): gone with the figures while a rest or "Start in"
/// has their place, there while a timed set counts.
@Suite("The words under a set's figures")
struct SetRoomUnderTests {
    private static func wait(_ kind: SlotCount.Kind) -> SlotCount {
        SlotCount(length: 30, state: .running(ends: .distantFuture), kind: kind)
    }

    @Test("A timed set's own count keeps what follows the set under it")
    func stayUnderCount() {
        #expect(SetRoom.underGoing(1, rest: Self.wait(.count)) == 0)
    }

    @Test("A rest and \"Start in\" take what follows the set with the figures")
    func goWithWaits() {
        #expect(SetRoom.underGoing(1, rest: Self.wait(.rest)) == 1)
        #expect(SetRoom.underGoing(1, rest: Self.wait(.startIn(time: "30 seconds"))) == 1)
        #expect(SetRoom.underGoing(0.4, rest: nil) == 0.4)
    }
}
