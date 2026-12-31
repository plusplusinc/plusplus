// Runs only where UIKit exists, so `swift test` on macOS compiles it away and stays fast.
#if canImport(UIKit) && !os(watchOS)

import SwiftUI
import Testing
@testable import DesignSystem

/// A subroutine's rows in a `ReorderStack` on its card, each with its grip, some with a day line
/// and some without, so their heights differ: at rest; the last held over the second's place, its
/// card raised as a rail's is; one held over the next card's rows; the second waiting to enter, its
/// place shut, and, by itself (`PlainArrival`), waiting and entered; and a rearrangement as it
/// starts and halfway (`RearrangeLift`, `LeavingLines`). The hold, the finger, and the haptics are
/// the phone's; where the gap opens is `RailDragTests`', and in which card `ReorderDragTests`'.
@Suite("Reorder stack, drawn")
struct ReorderStackSnapshotTests {
    private struct Item: Identifiable {
        let id: Int
        let title: String
        var next: WorkoutRow.Next?
        let length: String
    }

    private static let items = [
        Item(id: 1, title: "Push", length: "45 min"),
        Item(id: 2, title: "Pull", next: .up("Today"), length: "40 min"),
        Item(id: 3, title: "Legs", length: "50 min"),
        Item(id: 4, title: "Core", next: .coming("Thursday"), length: "15 min"),
    ]

    private func row(_ item: Item) -> SubroutineRow {
        SubroutineRow(item.title, place: item.id, length: item.length, next: item.next)
    }

    private func card(_ rows: some View) -> some View {
        Card { rows }.onSnapshotScreen()
    }

    /// The one stack of a page, `drag` its drag.
    private func stack(
        drag: ReorderDrag<Int, Int> = ReorderDrag(),
        arriving: Int? = nil,
    ) -> some View {
        Card {
            ReorderStack(
                Self.items,
                id: 0,
                drag: drag,
                arriving: arriving,
                onMove: { _ in },
                row: { row($0) },
            )
        }
        .reorderDrag(drag, among: [0]) { id, _ in
            Self.items.first { $0.id == id }.map { row($0) }
        }
        .onSnapshotScreen()
    }

    @Test("At rest, each row over its line")
    func atRest() {
        assertThemedSnapshots(of: stack(), width: 390)
    }

    @Test("The last row held over the second's place, raised on its card")
    func held() {
        var held = ReorderHold(lifted: 4, home: 0, origin: .end)
        held.slot = .before(2)
        assertThemedSnapshots(of: stack(drag: ReorderDrag(held: held, cardOffset: 12)), width: 390)
    }

    /// Two cards, one of three rows and one of two, a page's stacks 0 and 1.
    private func cards(drag: ReorderDrag<Int, Int>) -> some View {
        let more = [
            Item(id: 5, title: "Easy run", length: "30 min"),
            Item(id: 6, title: "Long run", next: .coming("Saturday"), length: "1 hr 10 min"),
        ]
        let stacks = [Array(Self.items.prefix(3)), more]
        return VStack(spacing: Spacing.md) {
            ForEach(0 ..< 2) { id in
                Card {
                    ReorderStack(stacks[id], id: id, drag: drag, onMove: { _ in }, row: { row($0) })
                }
            }
        }
        .reorderDrag(drag, among: [0, 1]) { id, _ in
            Self.items.first { $0.id == id }.map { row($0) }
        }
        .onSnapshotScreen()
    }

    @Test("A row of one card held over a place in the next, its own closed up")
    func heldOverAnother() {
        var held = ReorderHold(lifted: 2, home: 0, origin: .before(3))
        held.over = 1
        held.slot = .before(6)
        assertThemedSnapshots(of: cards(drag: ReorderDrag(held: held, cardOffset: 12)), width: 390)
    }

    /// The largest size adds only taller rows to the one above.
    @Test("A row held over a card that shuffles, its one gap under the last row")
    func heldOverShuffle() {
        var held = ReorderHold(lifted: 2, home: 0, origin: .before(3))
        held.over = 1
        held.entry = .last
        held.slot = .end
        assertThemedSnapshots(
            of: cards(drag: ReorderDrag(held: held, cardOffset: -40)),
            width: 390,
            atLargestSize: false,
        )
    }

    @Test("A row waiting to enter takes no room and draws nothing")
    func arriving() {
        assertThemedSnapshots(of: stack(arriving: 2), width: 390)
    }

    /// The rows on their way from the order 1, 2, 3, 4 to 2, 4, 1, 3, `progress` of the way.
    private func rearranging(at progress: CGFloat) -> some View {
        let byID = Dictionary(uniqueKeysWithValues: Self.items.map { ($0.id, $0) })
        return card(ReorderStack(
            [2, 4, 1, 3].compactMap { byID[$0] },
            rearrangingFrom: [1, 2, 3, 4],
            progress: progress,
        ) { row($0) })
    }

    // The rearrangement's places follow the rows' heights; the largest size adds only taller
    // rows.

    @Test("As a rearrangement starts, the rows flat and their lines off, the lines where they were")
    func rearrangeStarts() {
        assertThemedSnapshots(of: rearranging(at: 0), width: 390, atLargestSize: false)
    }

    @Test("Halfway through a rearrangement, the moving rows on their cards, one over another")
    func rearrangeHalfway() {
        assertThemedSnapshots(of: rearranging(at: 0.5), width: 390, atLargestSize: false)
    }

    @Test("A row waiting to enter (`PlainArrival`), and the same row entered")
    func plainArrival() {
        let rows = { (isArriving: Bool) in
            VStack(spacing: 0) {
                ForEach(Self.items.prefix(3)) { item in
                    row(item).modifier(PlainArrival(isArriving: isArriving && item.id == 2))
                }
            }
        }
        assertThemedSnapshots(
            of: VStack(spacing: 0) {
                card(rows(true))
                card(rows(false))
            },
            width: 390,
            atLargestSize: false,
        )
    }
}

#endif
