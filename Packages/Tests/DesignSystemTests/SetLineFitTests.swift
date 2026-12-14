import CoreGraphics
import Testing
@testable import DesignSystem

/// Which way each label on the current exercise's line reads, from the widths the text laid out
/// at against its bar's column (`SetLineLayout.shown(widths:column:)`). Each set gives three
/// widths, and gets three answers: in full, reps alone, its name.
@Suite("A set line's fit")
struct SetLineFitTests {
    private static func repeated<T>(_ set: [T], _ count: Int) -> [T] {
        Array(repeating: set, count: count).flatMap(\.self)
    }

    @Test("Every label in full where all fit, and a name that fits")
    func allFit() {
        let shown = SetLineLayout.shown(widths: Self.repeated([50, 20, 45], 3), column: 90)
        #expect(shown == Self.repeated([true, false, true], 3))
    }

    @Test("One label too wide in full: every label reads reps alone")
    func oneTooWide() {
        let shown = SetLineLayout.shown(
            widths: [40, 20, 45, 60, 20, 45, 40, 20, 45],
            column: 50,
        )
        #expect(shown == Self.repeated([false, true, true], 3))
    }

    @Test("A name wider than its bar shows nothing; the reps alone still show where they fit")
    func nameTooWide() {
        let shown = SetLineLayout.shown(widths: Self.repeated([40, 12, 45], 10), column: 25)
        #expect(shown == Self.repeated([false, true, false], 10))
    }
}
