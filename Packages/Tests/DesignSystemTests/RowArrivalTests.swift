import Testing
@testable import DesignSystem

/// An added row's way into its list, as Routine's: whatever interrupts it, no row is left waiting,
/// drawn empty, and no step is left set. Its look as it waits is `ReorderStackSnapshotTests`'.
@Suite("Row arrival")
struct RowArrivalTests {
    /// The rows in the list, and what was scrolled to and landed, in order.
    private final class List {
        var rows: Set<String> = ["push", "pull"]
        var scrolls: [Int] = []
        var landings = 0
    }

    private let arrival = RowArrival<String, Int>()
    private let list = List()

    /// Enters the waiting row, its list uncovered `after` now and its place opening for `length`.
    private func enter(after: Duration = .zero, opensFor length: Duration = .zero) {
        arrival.enter(
            uncovered: .now + after,
            on: nil,
            for: length,
            isListed: { [list] in list.rows.contains($0) },
            scroll: scroll,
            landed: { [list] in list.landings += 1 },
        )
    }

    private func scroll(to place: Int) -> ContinuousClock.Instant? {
        list.scrolls.append(place)
        return .now
    }

    private var isOver: Bool {
        arrival.step == nil && arrival.arriving == nil && arrival.opening == nil
    }

    @Test("A row waits until it enters, scrolled to once, where it is first laid out")
    func entersOnce() async {
        arrival.wait(for: "push")
        #expect(arrival.arriving == "push")
        enter()
        #expect(list.scrolls.isEmpty)
        arrival.measured(1, of: "push", scroll: scroll)
        // Moved by the scroll itself, and another row's place: neither scrolls.
        arrival.measured(2, of: "push", scroll: scroll)
        arrival.measured(3, of: "pull", scroll: scroll)
        #expect(arrival.arriving == "push")
        await arrival.sequence.ended()
        #expect(list.scrolls == [1])
        #expect(list.landings == 1)
        #expect(isOver)
    }

    @Test("A row that is never laid out still enters")
    func neverLaidOut() async {
        arrival.wait(for: "push")
        enter()
        await arrival.sequence.ended()
        #expect(list.landings == 1)
        #expect(isOver)
    }

    @Test("A row removed while it waits, before its beats or during them, leaves none waiting")
    func removedWhileWaiting() async {
        list.rows = []
        arrival.wait(for: "push")
        enter()
        #expect(isOver)

        list.rows = ["pull"]
        arrival.wait(for: "pull")
        enter()
        list.rows = []
        await arrival.sequence.ended()
        #expect(list.landings == 0)
        #expect(isOver)
    }

    @Test("The screen left while a row waits leaves none waiting, and nothing lands after")
    func leftWhileWaiting() async {
        arrival.wait(for: "push")
        enter()
        arrival.measured(1, of: "push", scroll: scroll)
        arrival.stop()
        #expect(isOver)
        await arrival.sequence.ended()
        #expect(list.landings == 0)
    }

    @Test("A row added while another's place opens takes over, and both have entered")
    func secondDuringTheFirst() async {
        arrival.wait(for: "push")
        arrival.measured(1, of: "push", scroll: scroll)
        // An opening with no end of its own, which only the second row can cut short.
        enter(opensFor: .seconds(3600))
        while arrival.opening == nil {
            await Task.yield()
        }
        #expect(arrival.arriving == nil)
        arrival.wait(for: "pull")
        #expect(arrival.arriving == "pull")
        #expect(arrival.opening == nil)
        enter()
        // The first row's place isn't the second's.
        #expect(list.scrolls == [1])
        arrival.measured(2, of: "pull", scroll: scroll)
        await arrival.sequence.ended()
        #expect(list.scrolls == [1, 2])
        #expect(list.landings == 1)
        #expect(isOver)
    }

    @Test("A row made off the screen waits with no beat playing, and none made leaves none")
    func madeRowWaits() async {
        arrival.wait { nil }
        await arrival.sequence.ended()
        enter()
        #expect(isOver)

        arrival.wait { "push" }
        await arrival.sequence.ended()
        #expect(arrival.arriving == "push")
        enter()
        // The screen appearing again mid-way starts nothing over.
        enter(after: .seconds(3600))
        await arrival.sequence.ended()
        #expect(list.landings == 1)
        #expect(isOver)
    }
}
