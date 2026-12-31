// Runs only where UIKit exists, so `swift test` on macOS compiles it away and stays fast.
#if canImport(UIKit) && !os(watchOS)

import SwiftUI
import Testing
import UIKit
@testable import DesignSystem

/// Two stacks laid out on a page, a row of the first dropped in the second through the drag's own
/// steps, with no touch: what `ReorderDragTests` can't see, that the page gives the drag its rows'
/// places, still has them once a push has covered it, and gives it their heights as they change
/// under the hold; and that the drop's layout is the hold's.
@MainActor
@Suite("Reorder drag, laid out")
struct ReorderDragLayoutTests {
    private struct Item: Identifiable {
        let id: Int
    }

    @Observable
    fileprivate final class Page {
        var stacks = [[1, 2, 3], [4, 5]]
        /// How much taller row 1 is than it was.
        var grown: CGFloat = 0
        /// What is pushed over the page.
        var path: [Int] = []
        @ObservationIgnored let drag = ReorderDrag<Int, Int>()
        /// Every place each row has been laid out at since this was last emptied.
        @ObservationIgnored var tops: [Int: Set<CGFloat>] = [:]
        /// Whether a push has covered the page.
        @ObservationIgnored var wasCovered = false

        /// Lifts row 2, 48 tall and under a row of 44, by its middle, and holds it over the second
        /// stack, just under row 4, 56 tall and up by the 48 it leaves: where the finger is.
        @discardableResult
        func holdOverTheSecond(in window: UIWindow) -> RailDrag.Finger {
            let (home, next) = (drag.place(of: 0).frame, drag.place(of: 1).frame)
            let start = RailDrag.Finger(inRail: home.minY + 44 + 24, inScrollView: 300)
            drag.lift(2, in: 0, at: start, edges: nil, reduceMotion: true)
            window.settle()
            tops = [:]
            let over = RailDrag.Finger(inRail: next.minY - 48 + 56 + 24, inScrollView: 300)
            drag.move(2, of: 0, to: over)
            window.settle()
            return over
        }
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
                            let grown = item.id == 1 ? page.grown : 0
                            Color.gray.frame(height: 40 + CGFloat(item.id) * 4 + grown)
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
                among: [0, 1],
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

    /// The page in a stack that pushes over it, as Routine is.
    private struct PushingHost: View {
        @Bindable var page: Page

        var body: some View {
            NavigationStack(path: $page.path) {
                Host(page: page)
                    .onDisappear { page.wasCovered = true }
                    .navigationDestination(for: Int.self) { _ in Color.gray }
            }
        }
    }

    private func window(showing host: some View) -> UIWindow {
        let window = UIWindow.sceneless(
            hosting: UIHostingController(rootView: host),
            at: .large,
        )
        window.settle()
        return window
    }

    @Test("Dropped in another stack, no row but the one dropped is laid out anywhere new")
    func dropMovesNothing() throws {
        let page = Page()
        let window = window(showing: Host(page: page))
        defer { window.isHidden = true }
        let resting = page.tops.compactMapValues(\.first)
        #expect(resting.count == 5)

        let over = page.holdOverTheSecond(in: window)
        #expect(page.drag.held?.over == 1)
        // The first closed up, so 3 and 4 moved, and the second opened under 4.
        #expect(Set(page.tops.keys).isSuperset(of: [3, 4]))
        let held = page.tops

        page.tops = [:]
        page.drag.letGo(2, of: 0, at: over, cancelled: false) { _ in }
        window.settle()
        #expect(page.stacks == [[1, 3], [4, 2, 5]])
        #expect(page.tops.keys.allSatisfy { $0 == 2 }, "\(page.tops) after \(held)")
        #expect(try #require(page.tops[2]).count == 1)
    }

    @Test("A push over the page and back, a row still drags into the other stack")
    func dragsAfterAPush() {
        let page = Page()
        let window = window(showing: PushingHost(page: page))
        defer { window.isHidden = true }
        page.path = [1]
        let deadline = Date.now.addingTimeInterval(2)
        while !page.wasCovered, Date.now < deadline {
            RunLoop.main.run(mode: .default, before: .now.addingTimeInterval(0.005))
        }
        #expect(page.wasCovered, "the page was never covered")
        page.path = []
        window.settle()

        page.holdOverTheSecond(in: window)
        #expect(page.drag.held?.over == 1)
    }

    @Test("A row growing under a hold, the card lowers onto the place its row then has")
    func dropsWhereRowsGrew() {
        let page = Page()
        let window = window(showing: Host(page: page))
        defer { window.isHidden = true }
        let over = page.holdOverTheSecond(in: window)
        page.grown = 20
        window.settle()
        page.drag.letGo(2, of: 0, at: over, cancelled: false) { _ in }
        window.settle()
        #expect(page.stacks == [[1, 3], [4, 2, 5]])
        #expect(page.drag.cardTop == page.drag.place(of: 1).frame.minY + 56)
    }
}

#endif
