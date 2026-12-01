// Runs only where UIKit exists, so `swift test` on macOS compiles it away and stays fast.
#if canImport(UIKit) && !os(watchOS)

import SwiftUI
import Testing
@testable import DesignSystem

/// Routine's rows in a `ReorderStack`, from plain values: at rest, one with its line under its
/// name; and the last held over the second's place, its card raised as a rail's is. The hold,
/// the finger, and the haptics are the phone's; where the gap opens is `RailDragTests`'.
@Suite("Reorder stack, drawn")
struct ReorderStackSnapshotTests {
    private struct Item: Identifiable {
        let id: Int
        let title: String
        var line: String?
    }

    private static let items = [
        Item(id: 1, title: "Push"),
        Item(id: 2, title: "Pull", line: "Up next, since Tuesday"),
        Item(id: 3, title: "Legs"),
    ]

    private func stack(drag: RailDragState<Int>? = nil, offset: CGFloat = 0) -> some View {
        ReorderStack(Self.items, drag: drag, cardOffset: offset) { item in
            OrderRow(place: item.id, title: item.title, line: item.line, isUp: item.line != nil)
        }
        .padding(Spacing.md)
        .background(Color.pp(.background))
    }

    @Test("Rows with one line and with two, at rest")
    func atRest() {
        assertThemedSnapshots(of: stack(), width: 390)
    }

    @Test("The last row held over the second's place, raised on its card")
    func held() {
        let drag = RailDragState(lifted: 3, origin: .end, slot: .before(2), grab: 20)
        assertThemedSnapshots(of: stack(drag: drag, offset: 12), width: 390)
    }
}

#endif
