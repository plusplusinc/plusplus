import Foundation
import Testing
@testable import DesignSystem

/// Which changes of a count's figure roll and which come at once (`RestBlock.rolls`), and when a
/// rest between sets lets its figure turn (`SlotCount.turnsFigure`).
struct CountRollTests {
    private static let running = block(.running(ends: .now + 30))
    private static let held = block(.held(left: 30, ends: .now + 30))

    private static func block(_ state: CountState) -> RestBlock {
        RestBlock(stage: .open, length: 60, state: state)
    }

    @Test("Each second going by rolls while the count runs, and its last, to 0:00, does not")
    func tick() {
        #expect(Self.running.rolls(on: .tick, to: 9))
        #expect(Self.running.rolls(on: .tick, to: 0.4))
        #expect(!Self.running.rolls(on: .tick, to: 0))
    }

    @Test("A held count, paused, ended, or leaving, never rolls a tick")
    func heldTick() {
        #expect(!Self.held.rolls(on: .tick, to: 30))
        // Leaving, a wait is held where it stood.
        #expect(!Self.running.holding(at: .now).rolls(on: .tick, to: 29))
        #expect(!RestBlock.closed.rolls(on: .tick, to: 30))
    }

    @Test("+15 s rolls an open count, paused included, but not a cut to 0:00")
    func moved() {
        #expect(Self.running.rolls(on: .moved, to: 45))
        #expect(Self.held.rolls(on: .moved, to: 45))
        #expect(!Self.running.rolls(on: .moved, to: 0))
        #expect(!RestBlock.closed.rolls(on: .moved, to: 45))
    }

    @Test("A new figure, any roll in flight dropped, held as it goes and on Skip rest, not paused")
    func cut() {
        let running = Self.running.figureKey(skips: 0)
        // Held by End, by a timed set's log, or after End as the room closes.
        #expect(Self.held.figureKey(skips: 0) != running)
        let closing = RestBlock(stage: .none, length: 60, state: .held(left: 30))
        #expect(closing.figureKey(skips: 0) != running)
        // Skip rest, in the tap's own change.
        #expect(Self.running.figureKey(skips: 1) != running)
        let paused = Self.block(.paused(left: 30, ends: .now + 30))
        #expect(paused.figureKey(skips: 0) == running)
        // Leaving while paused, a wait is held by its going.
        #expect(paused.holding(at: .now).figureKey(skips: 0) != running)
        // A rest between sets paused keeps its roll, as a rest between exercises does.
        let pausedBetweenSets = SlotCount(length: 60, state: .paused(left: 30), turns: true)
        #expect(pausedBetweenSets.block.figureKey(skips: 0) == running)
    }

    @Test("A count over goes on what it last showed: the time a skip held, 0:00 run out")
    func over() {
        func shows(_ last: CountState) -> Double {
            SlotCount(length: 60, state: .over(from: last)).block.left(at: .now)
        }
        #expect(shows(.held(left: 30)) == 30)
        #expect(shows(.running(ends: .now - 1)) == 0)
        // Its end noticed a moment early, it still goes at 0:00.
        #expect(shows(.running(ends: .now + 1)) == 0)
        // Over, a skipped count keeps the figure the skip put in; paused as it goes, it takes the
        // pause's.
        let skipped = SlotCount(length: 60, state: .over(from: .held(left: 30))).block
        #expect(skipped.figureKey(skips: 1) == Self.held.figureKey(skips: 1))
        let paused = SlotCount(length: 60, state: .over(from: .paused(left: 30))).block
        #expect(paused.figureKey(skips: 1) == Self.running.figureKey(skips: 1))
    }

    @Test("A count that runs out keeps its figure through 0:00 and the swap back")
    func runOut() {
        let running = SlotCount(length: 60, state: .running(ends: .now + 1), turns: true)
        let over = SlotCount(length: 60, state: .over(from: .running(ends: .now)))
        #expect(over.block.figureKey(skips: 0) == running.block.figureKey(skips: 0))
        // Between exercises its room closes, and leaving at 0:00, it holds nothing.
        #expect(RestBlock.closed.figureKey(skips: 0) == Self.running.figureKey(skips: 0))
        let ran = Self.block(.running(ends: .now - 1))
        #expect(ran.holding(at: .now).figureKey(skips: 0) == Self.running.figureKey(skips: 0))
        // After a skip, the count it put in stays through the swap back.
        #expect(over.block.figureKey(skips: 1) == running.block.figureKey(skips: 1))
    }

    @Test("A rest between sets turns its figure once up and as it goes, never as it comes in")
    func restBetweenSets() {
        let running = CountState.running(ends: .distantFuture)
        let coming = SlotCount(length: 60, state: running, turns: false)
        let up = SlotCount(length: 60, state: running, turns: true)
        // Skip rest cuts the count to 0:00 in the change that sends it back.
        let going = SlotCount(length: 60, state: .over(from: running), turns: false)
        #expect(!coming.turnsFigure)
        #expect(up.turnsFigure)
        #expect(going.turnsFigure)
    }
}
