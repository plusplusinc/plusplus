// Runs only where UIKit exists, so `swift test` on macOS compiles it away and stays fast.
#if canImport(UIKit) && !os(watchOS)

import SwiftUI
import Testing
@testable import DesignSystem

/// A subroutine's rows in a `ReorderStack` on its card, each with its grip, some with a day line
/// and some without, so their heights differ: at rest; the last held over the second's place, its
/// card raised as a rail's is; the second waiting to enter, its place shut, and, by itself
/// (`PlainArrival`), waiting and entered; and a rearrangement as it starts and halfway
/// (`RearrangeLift`, `LeavingLines`). The hold, the finger, and the haptics are the phone's; where
/// the gap opens is `RailDragTests`'.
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
        SubroutineRow(item.title, place: item.id, next: item.next, shape: .init(
            length: item.length,
            kind: "Strength",
            equipment: ["Barbell"],
            segments: [("Chest", 1)],
            fill: 1,
        ))
    }

    private func card(_ rows: some View) -> some View {
        Card { rows }.onSnapshotScreen()
    }

    private func stack(
        drag: RailDragState<Int>? = nil,
        offset: CGFloat = 0,
        arriving: Int? = nil,
    ) -> some View {
        card(ReorderStack(Self.items, drag: drag, cardOffset: offset, arriving: arriving) {
            row($0)
        })
    }

    @Test("At rest, each row over its line")
    func atRest() {
        assertThemedSnapshots(of: stack(), width: 390)
    }

    @Test("The last row held over the second's place, raised on its card")
    func held() {
        let drag = RailDragState(lifted: 4, origin: .end, slot: .before(2), grab: 20)
        assertThemedSnapshots(of: stack(drag: drag, offset: 12), width: 390)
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
