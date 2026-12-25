import CoreGraphics
import Testing
@testable import DesignSystem

/// Where the marker stands along a bar 300 wide, its slot 132 (from 84 to 216) and its marker 78,
/// 4 inside the slot's ends at a target of 121 to 138.
@Suite("Heart rate bar")
struct HeartRateBarTests {
    private static let layout = HeartRateBarLayout(width: 300, slot: 132, marker: 78, inset: 4)

    /// `CGFloat`, as the layout gives: `#expect` never finds one equal to a `Double`.
    private static func center(_ beats: Int) -> CGFloat {
        layout.center(of: beats, low: 121, high: 138)
    }

    @Test("At the low and the high the marker's edge is just inside the slot's, evenly between")
    func inRange() {
        #expect(Self.center(121) - 39 == 88)
        #expect(Self.center(138) + 39 == 212)
        let step = Self.center(130) - Self.center(129)
        #expect(abs(step - (173.0 - 127) / 17) < 0.001)
    }

    @Test("Outside it goes on to the line's end 8 beats out, and stops there")
    func outside() {
        #expect(Self.center(120) < Self.center(121))
        #expect(Self.center(113) - 39 == 0)
        #expect(Self.center(60) == Self.center(113))
        #expect(Self.center(146) + 39 == 300)
        #expect(Self.center(200) == Self.center(146))
    }

    @Test("A target with one end holds the marker in the slot past the end it doesn't have")
    func openEnds() {
        let easiest = { Self.layout.center(of: $0, low: nil, high: 119) }
        #expect(easiest(60) == Self.center(121))
        #expect(easiest(119) == Self.center(138))
        #expect(easiest(127) + 39 == 300)
        let hardest = { Self.layout.center(of: $0, low: 161, high: nil) }
        #expect(hardest(161) == Self.center(121))
        #expect(hardest(200) == Self.center(138))
        #expect(hardest(153) - 39 == 0)
    }

    @Test("The chevrons keep clear of a marker at the line's end")
    func chevrons() {
        #expect(Self.layout.chevronCenter(isLow: true) == 150)
        let narrow = HeartRateBarLayout(width: 168, slot: 62, marker: 47, inset: 3)
        #expect(narrow.chevronCenter(isLow: true) == 84)
        let grown = HeartRateBarLayout(width: 300, slot: 211, marker: 125, inset: 6)
        #expect(grown.chevronCenter(isLow: true) > 150)
        #expect(grown.chevronCenter(isLow: false) < 150)
    }

    @Test("VoiceOver says what the look shows")
    func spoken() {
        #expect(HeartRateHold.sample(114, .tooLow).spoken
            == "Heart rate 114, below your target, 121 to 138")
        #expect(HeartRateHold.sample(118, .notReached).spoken
            == "Heart rate 118, below your target, 121 to 138")
        #expect(HeartRateHold.sample(129).spoken == "Heart rate 129, in your target, 121 to 138")
        #expect(HeartRateHold.sample(145, .tooHigh).spoken
            == "Heart rate 145, above your target, 121 to 138")
        #expect(HeartRateHold.sample(nil).spoken
            == "Heart rate, no reading, your target, 121 to 138")
    }
}
