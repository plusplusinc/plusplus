// Runs only where UIKit exists, as the suites that use it do.
#if canImport(UIKit) && !os(watchOS)

import SwiftUI
import Testing
import UIKit
@testable import DesignSystem

/// A change to a bar's search puts the scroll view under it at its top, where the first match
/// is: a list keeps its scroll as its rows change, so the first matches sat above the screen.
/// The change here is the X's clearing, written through the binding typing writes through: a
/// text field in a window with no scene takes no typing. Add exercise's `List`, which no scroll
/// position moves, does it by its identity, which the running app shows.
@Suite("Bar search scroll")
struct BarSearchScrollTests {
    /// Rows as Workouts lists them, under a bar that scrolls sideways, as its filters do at the
    /// large text sizes.
    private struct Screen: View {
        @State private var query = "row"
        @State private var position = ScrollPosition()

        var body: some View {
            NavigationStack {
                ScrollView {
                    VStack(spacing: 0) {
                        // A search leaves half of them: still more than the screen holds.
                        ForEach(0 ..< (query.isEmpty ? 100 : 50), id: \.self) { row in
                            Text(verbatim: "Row \(row)").frame(height: 44)
                        }
                    }
                    .frame(maxWidth: .infinity)
                }
                .scrollPosition($position)
                .safeAreaBar(edge: .top) {
                    ScrollView(.horizontal) { Color.clear.frame(width: 900, height: 44) }
                }
                .navigationBarTitleDisplayMode(.inline)
                .modifier(BarSearch(
                    text: $query.showingTop(of: $position),
                    title: "Rows",
                    leading: GlassCloseButton("Close") { },
                    onOpen: { },
                    leadingRoom: 0,
                    phaseByHost: nil,
                    onSubmit: { },
                    startingAt: .open,
                ))
            }
        }
    }

    @Test("A change to the search shows the rows from their top, the filters' bar unmoved")
    func changeShowsTheTop() throws {
        let host = UIHostingController(rootView: Screen())
        let window = UIWindow.sceneless(hosting: host, at: .large)
        defer { window.isHidden = true }
        window.settle()
        let scrolls = window.views(of: UIScrollView.self)
        let rows = try #require(scrolls.first { $0.contentSize.height > window.bounds.height })
        let filters = try #require(scrolls.first { $0.contentSize.width > window.bounds.width })
        let top = -rows.adjustedContentInset.top
        let searched = rows.contentSize.height
        filters.contentOffset.x = 100
        rows.contentOffset.y = 900
        window.settle()

        try AccessibilityTree.whileOn {
            window.settle()
            // The bar hosts its items apart from the screen, each under a view of its own.
            let clear = try #require(
                window.views(of: UIView.self).lazy.flatMap(AccessibilityTree.leaves(under:))
                    .first { $0.accessibilityLabel == "Close search" },
            )
            #expect(clear.accessibilityActivate())
            window.settle()
        }
        try #require(rows.contentSize.height > searched, "The X didn't clear the search")
        #expect(abs(rows.contentOffset.y - top) < 1, "The rows show from \(rows.contentOffset.y)")
        #expect(filters.contentOffset.x == 100, "The filters' bar moved")
    }
}

extension UIView {
    /// Every view of `type` in this one, depth first.
    fileprivate func views<Found: UIView>(of type: Found.Type) -> [Found] {
        [self as? Found].compactMap(\.self) + subviews.flatMap { $0.views(of: type) }
    }
}

#endif
