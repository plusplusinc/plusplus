import CoreGraphics
import Testing
@testable import DesignSystem

/// A step on a lower set's line brings the ruler to it, which moves the line out from under the
/// finger. For a while after, a tap where a key was still steps; later, it is the ruler's.
@Suite("Quick taps on a set's keys")
struct StepRunTests {
    @Test("A tap counts as another step only just after the last one")
    func window() {
        let stepped = ContinuousClock.now
        #expect(StepRun.isRunning(since: stepped, at: stepped))
        #expect(!StepRun.isRunning(since: stepped, at: stepped + StepRun.length))
        #expect(!StepRun.isRunning(since: nil, at: stepped))
    }

    @Test("A tap lands on the key in its column, and on none between them")
    func columns() {
        let columns = StepLineLayout.Columns(valueWidth: 72, nameWidth: 64, isStacked: false)
        let keys = columns.keys(in: 360)
        #expect(columns.key(at: keys.minus + 1, width: 360) == .decrease)
        #expect(columns.key(at: keys.plus + 1, width: 360) == .increase)
        #expect(columns.key(at: keys.plus - 1, width: 360) == nil)
        #expect(columns.key(at: keys.minus - 1, width: 360) == nil)
    }

    @Test("The keys narrow, to a point, before the name or the number loses its room")
    func keyWidths() {
        func columns(value: CGFloat, name: CGFloat) -> StepLineLayout.Columns {
            .init(valueWidth: value, nameWidth: name, isStacked: false)
        }
        #expect(columns(value: 104, name: 64).keyWidth(in: 330) == 76)
        let large = columns(value: 130, name: 76)
        #expect(large.keyWidth(in: 330) == 62)
        #expect(large.keys(in: 330).minus == 76)
        #expect(columns(value: 200, name: 120).keyWidth(in: 330) == 60)
        // With sides, narrower, for their letters.
        let sides = StepLineLayout.Columns(
            valueWidth: 72,
            nameWidth: 104,
            sideWidth: 28,
            isStacked: false,
        )
        #expect(sides.keyWidth(in: 330) == 70)
    }
}
