import Foundation
import Testing
@testable import DesignSystem

/// What each state of a count gives its readers: the figure in the slot, the key's fill, and what
/// VoiceOver hears.
@Suite("A count's state")
struct CountStateTests {
    private nonisolated static let now = Date(timeIntervalSinceReferenceDate: 1000)
    private nonisolated static let ends = now.addingTimeInterval(20)

    @Test("A count standing still, by a pause or a cut, keeps the end it ran to; running, no time")
    func built() {
        let running = CountState(ends: Self.ends, left: nil, isPaused: false)
        #expect(running == .running(ends: Self.ends))
        let paused = CountState(ends: Self.ends, left: 20, isPaused: true)
        #expect(paused == .paused(left: 20, ends: Self.ends))
        let cut = CountState(ends: Self.ends, left: 20, isPaused: false)
        #expect(cut == .held(left: 20, ends: Self.ends))
        // The figure rolls as the end moves: a count stopping, or going, never moves it.
        for state in [paused, cut, .over(from: running), .over(from: cut)] {
            #expect(state.ends == running.ends, "\(state)")
        }
    }

    @Test(
        "The figure and the key's fill read the same time left, whatever the count's state",
        arguments: [
            CountState.running(ends: ends),
            .paused(left: 20, ends: ends),
            .held(left: 20, ends: ends),
            .held(left: 20),
        ],
    )
    func readersAgree(_ state: CountState) {
        let figure = SlotCount(length: 30, state: state, kind: .count)
        let fill = KeyFill(length: 30, state: state)
        #expect(figure.block.left(at: Self.now) == 20)
        #expect(fill.spokenDone(at: Self.now) == "10 of 30 seconds done")
        #expect(figure.isRunning)
        // Both redraw while it runs, and neither once it stands still.
        #expect(figure.block.ticks == !fill.holds)
        #expect(figure.block.ticks == (state == .running(ends: Self.ends)))
    }

    @Test(
        "Before it begins, and once over, a count is out of the slot; before, at its whole length",
    )
    func outOfTheSlot() {
        let waiting = SlotCount(length: 30, state: .waiting)
        #expect(!waiting.isRunning)
        #expect(!waiting.turnsFigure)
        #expect(waiting.block.left(at: Self.now) == 30)
        let over = SlotCount(length: 30, state: .over(from: .running(ends: Self.ends)))
        #expect(!over.isRunning)
        #expect(!over.block.ticks)
        #expect(KeyFill(length: 30, state: over.state).share(at: Self.now) == 1)
    }
}
