// Runs only where UIKit exists, so `swift test` on macOS compiles it away and stays fast.
#if canImport(UIKit) && !os(watchOS)

import DesignSystem
import SwiftUI
import Testing
import UIKit

/// Whether a screen's title is marked as under the bar, as its scroll view gets its height and as
/// it scrolls. Hosted, since the first report, from a scroll view 0 high, is SwiftUI's.
@MainActor
@Suite("Title under the bar")
struct TitleUnderBarTests {
    @Observable
    final class Screen {
        var height: CGFloat = 0
        var position = ScrollPosition()
        /// Every mark the title made, in order.
        @ObservationIgnored var marks: [Bool] = []
    }

    private struct Host: View {
        @Bindable var screen: Screen

        var body: some View {
            ScrollView {
                VStack(spacing: 0) {
                    Text("Workouts")
                        .marksTitle(underBar: Binding { screen.marks.last ?? false } set: {
                            screen.marks.append($0)
                        })
                    Color.clear.frame(height: 2000)
                }
                .frame(maxWidth: .infinity)
            }
            .scrollPosition($screen.position)
            .frame(height: screen.height)
        }
    }

    @Test("A title in a list still 0 high isn't marked under the bar; scrolled away, it is")
    func marksOnlyOnceLaidOut() {
        let screen = Screen()
        let host = UIHostingController(rootView: Host(screen: screen))
        let window = UIWindow.sceneless(hosting: host, at: .large)
        defer { window.isHidden = true }
        window.settle()
        screen.height = 600
        window.settle()
        #expect(!screen.marks.contains(true), "Marked as the list got its height: \(screen.marks)")
        screen.position.scrollTo(y: 500)
        window.settle()
        #expect(screen.marks.last == true, "Scrolled away, unmarked: \(screen.marks)")
        screen.position.scrollTo(y: 0)
        window.settle()
        #expect(screen.marks.last == false, "Back in sight, still marked: \(screen.marks)")
    }
}

#endif
