// Runs only where UIKit exists, so `swift test` on macOS compiles it away and stays fast.
#if canImport(UIKit) && !os(watchOS)

import QuartzCore
import SwiftUI
import Testing
import UIKit
@testable import DesignSystem

/// Where a swipe begun while the drawer settles starts from: how far open the drawer is drawn
/// (`DrawerSlide`). The swipe started from the settle's end, which the model holds from the
/// moment the settle starts, so a drawer caught as it slid shut jumped under the finger. Read
/// from a hosted view over the frames a settle plays on.
@MainActor
@Suite("Drawer slide")
struct DrawerSlideTests {
    @Observable
    final class Drawer {
        var phase = DrawerPhase.side(open: true)
    }

    private struct Host: View {
        let drawer: Drawer
        let drawn: DrawnProgress

        var body: some View {
            Color.clear
                .modifier(DrawerSlide(
                    phase: drawer.phase,
                    width: 324,
                    drawn: drawn,
                    reduceMotion: false,
                ))
        }
    }

    /// What the drawer reads as drawn on every frame while the settle plays.
    private final class Frames: NSObject {
        let drawn: DrawnProgress
        private(set) var reads: [CGFloat] = []

        init(drawn: DrawnProgress) {
            self.drawn = drawn
        }

        @objc func frame(_: CADisplayLink) {
            reads.append(drawn.value)
        }
    }

    private static let duration = 0.4

    @Test("While a settle plays, the drawer reads as drawn partway, not at the settle's end")
    func readsTheDrawnProgressMidSettle() throws {
        let drawer = Drawer()
        let drawn = DrawnProgress(value: 0)
        let window = UIWindow.sceneless(
            hosting: UIHostingController(rootView: Host(drawer: drawer, drawn: drawn)),
            at: .large,
        )
        defer { window.isHidden = true }
        window.settle()
        #expect(drawn.value == 1, "Open at rest reads \(drawn.value)")

        let frames = Frames(drawn: drawn)
        let link = CADisplayLink(target: frames, selector: #selector(Frames.frame(_:)))
        link.add(to: .main, forMode: .common)
        defer { link.invalidate() }
        withAnimation(.linear(duration: Self.duration)) { drawer.phase = .side(open: false) }
        // Real time is what's tested: the frames the settle draws, until it lands or well past
        // its end.
        let deadline = Date.now.addingTimeInterval(Self.duration + 0.6)
        while Date.now < deadline, drawn.value > 0 {
            RunLoop.main.run(mode: .default, before: .now.addingTimeInterval(0.005))
        }

        let reads = frames.reads
        try #require(reads.count >= 4, "Only \(reads.count) frames shown")
        #expect(
            reads.contains { $0 > 0.1 && $0 < 0.9 },
            "A settle from 1 to 0 read, frame by frame, \(reads)",
        )
        #expect(drawn.value == 0, "Landed reads \(drawn.value)")
    }

    /// A drawer opened and closed by what keeps it, noting each drawer built and where the
    /// screen's leading edge was drawn as one left.
    @Observable
    final class Keeper {
        var isOpen = true
        @ObservationIgnored var edge: CGFloat = 0
        @ObservationIgnored var arrived: [UUID] = []
        @ObservationIgnored var leftAt: [CGFloat] = []
    }

    private struct Menu: View {
        let keeper: Keeper
        @State private var id = UUID()

        var body: some View {
            Color.clear
                .onAppear { keeper.arrived.append(id) }
                .onDisappear { keeper.leftAt.append(keeper.edge) }
        }
    }

    private struct Screen: View {
        @Bindable var keeper: Keeper

        var body: some View {
            SideDrawer(isOpen: $keeper.isOpen) {
                Menu(keeper: keeper)
            } content: {
                Color.clear
                    .onGeometryChange(for: CGFloat.self) { $0.frame(in: .global).minX } action: {
                        keeper.edge = $0
                    }
            }
        }
    }

    /// The drawer once left from an animation's completion, which can run before the first frame.
    @Test("A closing drawer leaves once the screen is over it, and the next open builds it anew")
    func leavesAsItIsCovered() throws {
        let keeper = Keeper()
        let window = UIWindow.sceneless(
            hosting: UIHostingController(rootView: Screen(keeper: keeper)),
            at: .large,
        )
        defer { window.isHidden = true }
        window.settle()
        try #require(keeper.arrived.count == 1)
        let open = keeper.edge
        try #require(open > 100, "Open, the screen's edge is at \(open)")

        // Real time is what's tested: the frames of the close.
        keeper.isOpen = false
        let deadline = Date.now.addingTimeInterval(1)
        while Date.now < deadline, keeper.leftAt.isEmpty {
            RunLoop.main.run(mode: .default, before: .now.addingTimeInterval(0.005))
        }
        let left = try #require(keeper.leftAt.first, "The drawer never left")
        // Loose, since the edge read may be a frame or more old: left as its close began, the
        // drawer goes with the edge still near `open`.
        #expect(left < open / 2, "It left with the screen's edge at \(left)")

        keeper.isOpen = true
        window.settle()
        #expect(keeper.arrived.count == 2)
        #expect(Set(keeper.arrived).count == 2, "The next open kept the last one's state")
    }
}

#endif
