// Runs only where UIKit exists, so `swift test` on macOS compiles it away and stays fast.
#if canImport(UIKit) && !os(watchOS)

import DesignSystem
import SwiftUI
import Testing
import UIKit

/// Reduce Motion's fade through, on the frames a hosted view draws.
@MainActor
@Suite("One page fading through to another")
struct FadeThroughTests {
    /// How much of each page every frame drew, kept out of the view's state.
    private final class Drawn {
        var going: CGFloat = 1
        var coming: CGFloat = 0
    }

    @MainActor @Observable
    final class Pages {
        var hasTurned = false
    }

    /// Records how shown a page is on each frame.
    private struct Shown: ViewModifier, Animatable {
        var animatableData: CGFloat
        let record: (CGFloat) -> Void

        func body(content: Content) -> some View {
            record(animatableData)
            return content.opacity(animatableData)
        }
    }

    private struct Host: View {
        let pages: Pages
        let drawn: Drawn

        var body: some View {
            ZStack {
                Text("Workout").animation(.fadeOut) {
                    $0.modifier(Shown(animatableData: pages.hasTurned ? 0 : 1) {
                        drawn.going = $0
                    })
                }
                Text("Its log").animation(.fadeAfterOut) {
                    $0.modifier(Shown(animatableData: pages.hasTurned ? 1 : 0) {
                        drawn.coming = $0
                    })
                }
            }
        }
    }

    @Test("The page going is gone before the one coming shows, so their words never overlap")
    func neverBoth() {
        let pages = Pages()
        let drawn = Drawn()
        let window = UIWindow.sceneless(
            hosting: UIHostingController(rootView: Host(pages: pages, drawn: drawn)),
            at: .large,
        )
        window.settle()
        pages.hasTurned = true
        var partway = 0
        let deadline = Date.now.addingTimeInterval(2)
        while drawn.coming < 1, Date.now < deadline {
            RunLoop.main.run(mode: .default, before: .now.addingTimeInterval(0.01))
            #expect(min(drawn.going, drawn.coming) < 0.02)
            if drawn.going > 0, drawn.going < 1 { partway += 1 }
        }
        #expect(drawn.going == 0)
        #expect(drawn.coming == 1)
        #expect(partway > 0, "It cut: no frame was partway")
    }
}

#endif
