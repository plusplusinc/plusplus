import Testing
@testable import DesignSystem

/// A step on a lower set's line brings the ruler to it, which moves the line out from under the
/// finger. For a while after, a tap where a key was still steps; later, it is the ruler's.
@Suite("Quick taps on a set's keys")
struct StepRunTests {
    @Test("A tap counts as another step only just after the last one")
    func window() {
        let stepped = ContinuousClock.now
        let run = StepRun.stepping(since: stepped)
        #expect(run.isStepping(at: stepped))
        #expect(!run.isStepping(at: stepped + StepRun.length))
        #expect(!StepRun.settled.isStepping(at: stepped))
    }

    @Test("A tap lands on the key in its column, and on none between them")
    func columns() {
        let columns = StepLineLayout.Columns(valueWidth: 72, isStacked: false)
        let keys = columns.keys(in: 360)
        #expect(columns.key(at: keys.minus + 1, width: 360) == .decrease)
        #expect(columns.key(at: keys.plus + 1, width: 360) == .increase)
        #expect(columns.key(at: keys.plus - 1, width: 360) == nil)
        #expect(columns.key(at: keys.minus - 1, width: 360) == nil)
    }
}
