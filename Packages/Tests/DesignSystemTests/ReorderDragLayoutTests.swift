// Runs only where UIKit exists, so `swift test` on macOS compiles it away and stays fast.
#if canImport(UIKit) && !os(watchOS)

import SwiftUI
import Testing
import UIKit
@testable import DesignSystem

/// Two stacks laid out on a page, a row of the first dropped in the second through the drag's own
/// steps, with no touch: what `ReorderDragTests` can't see, that the page gives the drag its rows'
/// places, and that the drop's layout is the hold's.
@MainActor
@Suite("Reorder drag, laid out")
struct ReorderDragLayoutTests {
    private struct Item: Identifiable {
        let id: Int
    }

    @Observable
    fileprivate final class Page {
        var stacks = [[1, 2, 3], [4, 5]]
        @ObservationIgnored let drag = ReorderDrag<Int, Int>()
        /// Every place each row has been laid out at since this was last emptied.
        @ObservationIgnored var tops: [Int: Set<CGFloat>] = [:]
    }

    private struct Host: View {
        let page: Page

        var body: some View {
            VStack(spacing: 20) {
                ForEach(0 ..< 2) { stack in
                    ReorderStack(
                        page.stacks[stack].map(Item.init),
                        id: stack,
                        drag: page.drag,
                        onMove: { _ in },
                        row: { item in
                            // Each its own height, so rows that trade places can't pass.
                            Color.gray.frame(height: 40 + CGFloat(item.id) * 4)
                                .onGeometryChange(for: CGFloat.self) {
                                    $0.frame(in: .global).minY
                                } action: {
                                    page.tops[item.id, default: []].insert($0)
                                }
                        },
                    )
                    .padding(.vertical, 20)
                    .reorderZone(page.drag, for: stack)
                }
            }
            .reorderDrag(
                page.drag,
                card: { _, _ in Color.blue.frame(height: 48) },
                entry: { _, _ in .placed },
                onCross: { crossing in
                    page.stacks[crossing.from].removeAll { $0 == crossing.row }
                    page.stacks[crossing.to] = crossing.rows
                    return crossing.rows
                },
            )
        }
    }

    @Test("Dropped in another stack, no row but the one dropped is laid out anywhere new")
    func dropMovesNothing() throws {
        let page = Page()
        let window = UIWindow.sceneless(
            hosting: UIHostingController(rootView: Host(page: page)),
            at: .large,
        )
        defer { window.isHidden = true }
        window.settle()
        let resting = page.tops.compactMapValues(\.first)
        #expect(resting.count == 5)

        let drag = page.drag
        let (home, next) = (drag.place(of: 0).frame, drag.place(of: 1).frame)
        // Row 2, 48 tall and under a row of 44, by its middle, to just under row 4, 56 tall and
        // up by the 48 it leaves.
        let start = RailDrag.Finger(inRail: home.minY + 44 + 24, inScrollView: 300)
        drag.lift(2, in: 0, at: start, edges: nil, reduceMotion: true)
        window.settle()
        page.tops = [:]
        let over = RailDrag.Finger(inRail: next.minY - 48 + 56 + 24, inScrollView: 300)
        drag.move(2, of: 0, to: over)
        window.settle()
        #expect(drag.held?.over == 1)
        // The first closed up, so 3 and 4 moved, and the second opened under 4.
        #expect(Set(page.tops.keys).isSuperset(of: [3, 4]))
        let held = page.tops

        page.tops = [:]
        drag.letGo(2, of: 0, at: over, cancelled: false) { _ in }
        window.settle()
        #expect(page.stacks == [[1, 3], [4, 2, 5]])
        #expect(page.tops.keys.allSatisfy { $0 == 2 }, "\(page.tops) after \(held)")
        #expect(try #require(page.tops[2]).count == 1)
    }
}

#endif
