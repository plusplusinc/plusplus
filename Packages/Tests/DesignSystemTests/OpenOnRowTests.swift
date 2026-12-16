// Runs only where UIKit exists, so `swift test` on macOS compiles it away and stays fast.
#if canImport(UIKit) && !os(watchOS)

import DesignSystem
import SwiftUI
import Testing
import UIKit

/// A list opened on a row below the screen, as a relaunch into a workout opens on its current
/// exercise: the row asks for the jump from its first place, and what points back to it reads
/// `ScrollBeat.isJumping` first. Settled from the row's place before the list reports the jump,
/// the way back pointed down to the row the list was landing on, and a bar under the list taller
/// while it points back, as the workout's key is at the largest text sizes, changed the list's
/// height in the same frame, which SwiftUI logged as an `OnScrollGeometryChange` fault.
@MainActor
@Suite("Opening on a row")
struct OpenOnRowTests {
    @Observable
    final class List {
        var position = ScrollPosition()
        var pointsBack = false
        @ObservationIgnored var hasOpened = false
        @ObservationIgnored var hasPointedBack = false
        @ObservationIgnored var heights: [CGFloat] = []
        @ObservationIgnored let beat = ScrollBeat()

        /// The row's place, as `WorkoutScreen.placeCurrent(_:)` takes it: opens on the row once
        /// the list has a height, then settles the way back unless the jump is still to come.
        func placed(isAway: Bool) {
            if !hasOpened {
                hasOpened = true
                position.scrollTo(y: OpenOnRowTests.rowTop)
                beat.jumped(to: OpenOnRowTests.rowTop)
            }
            guard !beat.isJumping else { return }
            pointsBack = isAway
            hasPointedBack = hasPointedBack || isAway
        }
    }

    static let rowTop: CGFloat = 1200

    /// Where the row is against what the list shows, or nothing yet, before the list has a
    /// height.
    private nonisolated enum Place: Equatable {
        case unlaid
        case inView
        case away

        init(_ proxy: GeometryProxy) {
            guard let visible = proxy.bounds(of: .scrollView), visible.height > 0 else {
                self = .unlaid
                return
            }
            let row = CGRect(origin: .zero, size: proxy.size)
            self = row.intersects(visible) ? .inView : .away
        }
    }

    private struct Host: View {
        @Bindable var list: List

        var body: some View {
            ScrollView {
                VStack(spacing: 0) {
                    Color.clear.frame(height: OpenOnRowTests.rowTop)
                    Color.clear.frame(height: 100)
                        .onGeometryChange(for: Place.self, of: Place.init) { place in
                            if place != .unlaid {
                                list.placed(isAway: place == .away)
                            }
                        }
                    Color.clear.frame(height: 1200)
                }
                .frame(maxWidth: .infinity)
            }
            .scrollPosition($list.position)
            .safeAreaInset(edge: .bottom) {
                Color.clear.frame(height: list.pointsBack ? 160 : 60)
            }
            .onScrollGeometryChange(for: ScrollExtent.self, of: ScrollExtent.init) { _, extent in
                list.beat.listMoved(to: extent, asked: list.position)
                if extent.containerHeight > 0 {
                    list.heights.append(extent.containerHeight)
                }
            }
        }
    }

    @Test(
        "Opened on a row below the screen, nothing points back to it, and the list's height holds",
    )
    func openingHoldsTheWayBack() throws {
        let list = List()
        let host = UIHostingController(rootView: Host(list: list))
        let window = UIWindow.sceneless(hosting: host, at: .large)
        window.settle()
        let scroll = try #require(window.firstScrollView, "No scroll view hosted")
        let resting = scroll.contentOffset.y + scroll.adjustedContentInset.top
        #expect(abs(resting - Self.rowTop) < 0.5, "Rests at \(resting)")
        #expect(!list.hasPointedBack, "Pointed back to the row the list was landing on")
        #expect(Set(list.heights).count == 1, "The list's height went \(list.heights)")
        #expect(!list.beat.isJumping, "The landing was reported")
    }
}

#endif
