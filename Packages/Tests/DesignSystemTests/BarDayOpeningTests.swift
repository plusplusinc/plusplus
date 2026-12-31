// Runs only where UIKit exists, so `swift test` on macOS compiles it away and stays fast.
#if canImport(UIKit) && !os(watchOS)

import SwiftUI
import Testing
import UIKit
@testable import DesignSystem

/// A screen's bar is laid out more than once as it opens. The day in it (`BarDay`) has all its
/// room from the first of them, so it opens at the width it keeps.
@MainActor
@Suite("The day in the bar as its screen opens")
struct BarDayOpeningTests {
    @Observable
    final class App {
        var isLaunched = false
        var path: [Int] = []
        /// Every width the day has had, on the first screen and on the one pushed.
        @ObservationIgnored var widths: [Int: [CGFloat]] = [:]
    }

    private static let day = BarDay(
        .init(.coming("Thursday")),
        time: "6:30 PM",
        length: "20m",
        spoken: "",
        menu: WorkoutMenu(next: .notScheduled),
    )

    /// A screen with the bar's trailing end as the workout's screen has it.
    private struct Screen: View {
        let app: App
        let id: Int
        @State private var widths = BarWidths(leading: Touch.minimum)
        @Environment(\.screenWidth) private var screenWidth

        var body: some View {
            Color.black
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .topBarTrailing) {
                        BarEnd(beside: 0, room: widths.trailingRoom(on: screenWidth)) {
                            day.onGeometryChange(for: CGFloat.self, of: \.size.width) { width in
                                app.widths[id, default: []].append(width)
                                widths.day = width
                            }
                        }
                        .inBarEndItem(width: widths.day ?? 0, animation: nil)
                    }
                }
        }
    }

    private struct Host: View {
        @Bindable var app: App

        var body: some View {
            Group {
                if app.isLaunched {
                    NavigationStack(path: $app.path) {
                        Screen(app: app, id: 0)
                            .navigationDestination(for: Int.self) { Screen(app: app, id: $0) }
                    }
                } else {
                    Color.black
                }
            }
            .measuresScreenWidth()
        }
    }

    @Test("At launch and pushed, it has one width, with room for its clock time")
    func opensAtItsWidth() throws {
        let app = App()
        let window = UIWindow.sceneless(
            hosting: UIHostingController(rootView: Host(app: app)),
            // A size set on the window reaches the bar only after its first layout.
            at: .large,
        )
        defer { window.isHidden = true }
        window.settle()
        app.isLaunched = true
        try waitForDay(on: 0, of: app, in: window)
        app.path = [1]
        try waitForDay(on: 1, of: app, in: window)

        let whole = UIHostingController(rootView: Self.day)
            .sizeThatFits(in: CGSize(width: 402, height: 100)).width
        // The bar can make its item again as it opens, measuring the same width twice.
        #expect(Set(app.widths[0] ?? []) == [whole], "at launch: \(app.widths)")
        #expect(Set(app.widths[1] ?? []) == [whole], "pushed: \(app.widths)")
    }

    private func waitForDay(on screen: Int, of app: App, in window: UIWindow) throws {
        let deadline = Date.now.addingTimeInterval(2)
        while app.widths[screen] == nil, Date.now < deadline {
            RunLoop.main.run(mode: .default, before: .now.addingTimeInterval(0.005))
        }
        try #require(app.widths[screen] != nil, "the day never appeared on screen \(screen)")
        // The rest of the opening's layouts.
        window.settle()
    }
}

#endif
