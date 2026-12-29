import Testing
@testable import DesignSystem

@Suite("Spaced parts")
struct SpacedPartsTests {
    @Test("A line sets its parts apart by a gap alone, each part kept whole")
    func joined() {
        let text = SpacedParts.text(["3 × 10 reps per side", "20 lb/side"], stacked: false)
        // Only the gap can break.
        #expect(text?.replacingOccurrences(of: "\u{00A0}", with: "_")
            == "3_×_10_reps_per_side\u{2003}20_lb/side")
        #expect(SpacedParts.text(["1m per side"], stacked: false)
            == "1m\u{00A0}per\u{00A0}side")
    }

    @Test("Stacked, at the accessibility sizes, a part to a line")
    func stacked() {
        #expect(SpacedParts.text(["5 × 5 reps", "135 lb"], stacked: true)
            == "5 × 5 reps\n135 lb")
    }

    @Test("No parts, no line")
    func empty() {
        #expect(SpacedParts.text([], stacked: false) == nil)
        #expect(SpacedParts.text([], stacked: true) == nil)
    }
}
