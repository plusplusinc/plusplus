// Runs only where UIKit exists, so `swift test` on macOS compiles it away and stays fast.
#if canImport(UIKit) && !os(watchOS)

import SwiftUI
import Testing
import UIKit
@testable import DesignSystem

/// A finished workout's list in a hosted window, scrolled as a finger would and opened as a tap
/// does.
@MainActor
@Suite("A finished workout's list as it scrolls and opens")
struct FinishedListTests {
    /// What the list last drew, kept out of its state.
    private final class Drawn {
        var open: Int?
        var pick: (Int) -> Void = { _ in }
        /// Each row's frame in the window.
        var rows: [Int: CGRect] = [:]
    }

    private struct Item: Identifiable {
        let id: Int
    }

    private struct Host: View {
        let drawn: Drawn

        var body: some View {
            FinishedList(
                (0 ..< 20).map(Item.init),
                links: [],
                undone: [],
                hasChart: true,
            ) {
                Color.clear.frame(height: 160)
            } chart: { open, pick in
                Color.clear.frame(height: 160)
                    .onChange(of: open, initial: true) {
                        drawn.open = open
                        drawn.pick = pick
                    }
            } row: { item, state in
                FinishedRow(
                    "Exercise \(item.id)",
                    line: .init(done: "3 × 5", spoken: ""),
                    state: state,
                ) {
                    Color.clear.frame(height: 150)
                }
                .onGeometryChange(for: CGRect.self) { $0.frame(in: .global) } action: {
                    drawn.rows[item.id] = $0
                }
            }
            .transaction { $0.animation = nil }
        }
    }

    private func host(_ drawn: Drawn) throws -> (window: UIWindow, scroll: UIScrollView) {
        let window = UIWindow.sceneless(
            hosting: UIHostingController(rootView: Host(drawn: drawn)),
            at: .large,
        )
        window.settle()
        return try (window, #require(window.firstScrollView, "No scroll view hosted"))
    }

    @Test("Scrolling changes no row, and moves each as far as the finger")
    func scrolls() throws {
        let drawn = Drawn()
        let (window, scroll) = try host(drawn)
        let inset = scroll.adjustedContentInset.top
        let start = drawn.rows
        #expect(start.count == 20)
        let end = scroll.contentSize.height - scroll.bounds.height
        for y in stride(from: CGFloat(0), through: end, by: 37) {
            scroll.contentOffset.y = y - inset
            window.settle()
            #expect(drawn.open == 0)
            for (row, frame) in drawn.rows {
                let first = try #require(start[row])
                #expect(abs(frame.height - first.height) < 0.01, "Row \(row) at \(y)")
                #expect(abs(frame.minY - first.minY + y) < 0.01, "Row \(row) at \(y)")
            }
        }
    }

    @Test("A row opened with the one over it closing stays where it is, in a list just as tall")
    func opens() throws {
        let drawn = Drawn()
        let (window, scroll) = try host(drawn)
        let tall = scroll.contentSize.height
        scroll.contentOffset.y = 400 - scroll.adjustedContentInset.top
        window.settle()
        let before = try #require(drawn.rows[4])
        drawn.pick(4)
        window.settle()
        #expect(drawn.open == 4)
        let after = try #require(drawn.rows[4])
        #expect(abs(after.minY - before.minY) < 0.5)
        #expect(after.height > before.height + 100)
        #expect(abs(scroll.contentSize.height - tall) < 0.5)
    }
}

#endif
