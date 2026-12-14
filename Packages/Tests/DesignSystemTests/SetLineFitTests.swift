import CoreGraphics
import Testing
@testable import DesignSystem

/// Which way each label on the current exercise's line reads, from the widths the text laid out
/// at against its bar's column (`SetLineLayout.shown(widths:column:gap:)`). Each set gives three
/// widths, and gets three answers: in full, reps alone, its name.
@Suite("A set line's fit")
struct SetLineFitTests {
    private static func repeated<T>(_ set: [T], _ count: Int) -> [T] {
        Array(repeating: set, count: count).flatMap(\.self)
    }

    private static func shown(_ widths: [CGFloat], column: CGFloat) -> [Bool] {
        SetLineLayout.shown(widths: widths, column: column, gap: Spacing.xs)
    }

    @Test("Every label in full where all fit, and a name that fits")
    func allFit() {
        let shown = Self.shown(Self.repeated([50, 20, 45], 3), column: 90)
        #expect(shown == Self.repeated([true, false, true], 3))
    }

    @Test("One label too wide in full: every label reads reps alone")
    func oneTooWide() {
        let shown = Self.shown([40, 20, 45, 60, 20, 45, 40, 20, 45], column: 50)
        #expect(shown == Self.repeated([false, true, true], 3))
    }

    @Test("Labels in full that fit their columns but nearly touch their neighbors: reps alone")
    func tooCloseInFull() {
        // Six sets of "10×35" on a phone's line: 46 pt labels in 46.7 pt columns, 4 pt apart,
        // left under 5 pt between them.
        let close = Self.shown(Self.repeated([46, 20, 40], 6), column: 46.7)
        #expect(close == Self.repeated([false, true, true], 6))
        // With just the gap's room before the next column, in full.
        let spaced = Self.shown(
            Self.repeated([46, 20, 40], 6),
            column: 46 + SetLineLayout.labelGap - Spacing.xs,
        )
        #expect(spaced == Self.repeated([true, false, true], 6))
    }

    @Test("A name wider than its bar shows nothing; the reps alone still show where they fit")
    func nameTooWide() {
        let shown = Self.shown(Self.repeated([40, 12, 45], 10), column: 25)
        #expect(shown == Self.repeated([false, true, false], 10))
    }
}
