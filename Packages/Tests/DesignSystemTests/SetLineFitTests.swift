import CoreGraphics
import Testing
@testable import DesignSystem

/// Which way each label on the current exercise's line reads, from the widths the text laid out
/// at against its bar's column (`SetLineLayout.shown(widths:column:gap:)`). Each set gives two
/// widths, and gets two answers: in full, reps alone.
@Suite("A set line's fit")
struct SetLineFitTests {
    private static func repeated<T>(_ set: [T], _ count: Int) -> [T] {
        Array(repeating: set, count: count).flatMap(\.self)
    }

    private static func shown(_ widths: [CGFloat], column: CGFloat) -> [Bool] {
        SetLineLayout.shown(widths: widths, column: column, gap: Spacing.xs)
    }

    @Test("Every label in full where all fit")
    func allFit() {
        let shown = Self.shown(Self.repeated([50, 20], 3), column: 90)
        #expect(shown == Self.repeated([true, false], 3))
    }

    @Test("One label too wide in full: every label reads reps alone")
    func oneTooWide() {
        let shown = Self.shown([40, 20, 60, 20, 40, 20], column: 50)
        #expect(shown == Self.repeated([false, true], 3))
    }

    @Test("Labels in full that fit their columns but nearly touch their neighbors: reps alone")
    func tooCloseInFull() {
        // Six sets of "10×35" on a phone's line: 46 pt labels in 46.7 pt columns, 4 pt apart,
        // left under 5 pt between them.
        let close = Self.shown(Self.repeated([46, 20], 6), column: 46.7)
        #expect(close == Self.repeated([false, true], 6))
        // With just the gap's room before the next column, in full.
        let spaced = Self.shown(
            Self.repeated([46, 20], 6),
            column: 46 + SetLineLayout.labelGap - Spacing.xs,
        )
        #expect(spaced == Self.repeated([true, false], 6))
    }

    @Test("Reps alone wider than their bar show nothing")
    func repsTooWide() {
        let shown = Self.shown(Self.repeated([40, 30], 10), column: 25)
        #expect(shown == Self.repeated([false, false], 10))
    }

    @Test("The side's word fits on its own, else its letter, and never changes the others")
    func side() {
        func shown(_ widths: [CGFloat], column: CGFloat) -> [Bool] {
            SetLineLayout.shown(widths: widths, column: column, gap: 6, side: 0)
        }
        #expect(shown([30, 8, 46, 20], column: 60) == [true, false, true, false])
        #expect(shown([30, 8, 70, 20], column: 60) == [true, false, false, true])
        #expect(shown([30, 8, 46, 20], column: 25) == [false, true, false, true])
    }

    @Test("A logged set's numbers read purple; the set it is on and those to come, gray")
    func colors() {
        #expect(SetLine.color(of: .logged) == .done)
        #expect(SetLine.color(of: .current) == .textSecondary)
        #expect(SetLine.color(of: .toCome) == .textSecondary)
    }
}
