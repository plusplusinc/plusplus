// Runs only where UIKit exists, so `swift test` on macOS compiles it away and stays fast.
#if canImport(UIKit) && !os(watchOS)

import SwiftUI
import Testing
import UIKit
@testable import DesignSystem

/// A finished workout's list in a hosted window, scrolled as a finger would.
@MainActor
@Suite("A finished workout's list as it scrolls")
struct FinishedListTests {
    /// What the list last drew, kept out of its state.
    private final class Drawn {
        var open: Int?
    }

    private struct Item: Identifiable {
        let id: Int
    }

    private struct Host: View {
        let drawn: Drawn

        var body: some View {
            FinishedList(
                (0 ..< 8).map(Item.init),
                links: [],
                undone: [],
                hasChart: true,
            ) {
                Color.clear.frame(height: 160)
            } chart: { open, _ in
                Color.clear.frame(height: 160)
                    .onChange(of: open, initial: true) { drawn.open = open }
            } row: { item, state in
                FinishedRow(
                    "Exercise \(item.id)",
                    line: .init(done: "3 × 5", spoken: ""),
                    state: state,
                ) {
                    Color.clear.frame(height: 150)
                }
            }
            .transaction { $0.disablesAnimations = true }
        }
    }

    @Test("One opens for each step of scrolling, and it stops where it is let go")
    func opensAsItScrolls() throws {
        let drawn = Drawn()
        let window = UIWindow.sceneless(
            hosting: UIHostingController(rootView: Host(drawn: drawn)),
            at: .large,
        )
        window.settle()
        let scroll = try #require(window.firstScrollView, "No scroll view hosted")
        let inset = scroll.adjustedContentInset.top
        #expect(drawn.open == 0)
        for row in 0 ..< 8 {
            let y = 160 + CGFloat(row) * FinishedPlaces.step + 20
            scroll.contentOffset.y = y - inset
            window.settle()
            #expect(drawn.open == row, "Scrolled to \(y)")
            #expect(scroll.contentOffset.y == y - inset, "Nothing pulls it after")
        }
        scroll.contentOffset.y = -inset
        window.settle()
        #expect(drawn.open == 0)
    }
}

#endif
