// Runs only where UIKit exists, so `swift test` on macOS compiles it away and stays fast.
#if canImport(UIKit) && !os(watchOS)

import QuartzCore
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
        /// What a tap on each row does.
        var picks: [Int: () -> Void] = [:]
        /// Each row's frame in the window.
        var rows: [Int: CGRect] = [:]
        /// In the row a tap opens, to read where it is on the screen: a frame read in SwiftUI
        /// leaves out what a visual effect moves.
        let mark = UIView()
    }

    private struct Mark: UIViewRepresentable {
        let view: UIView

        func makeUIView(context _: Context) -> UIView {
            view
        }

        func updateUIView(_: UIView, context _: Context) { }
    }

    /// Where a view is drawn, frame by frame.
    private final class Frames: NSObject {
        let view: UIView
        private(set) var tops: [CGFloat] = []

        init(of view: UIView) {
            self.view = view
        }

        var top: CGFloat {
            view.convert(view.bounds, to: nil).minY
        }

        @objc func frame(_: CADisplayLink) {
            tops.append(top)
        }
    }

    private struct Item: Identifiable {
        let id: Int
    }

    private struct Host: View {
        let drawn: Drawn
        var moves = false

        var body: some View {
            FinishedList(
                (0 ..< 20).map(Item.init),
                links: [],
                undone: [],
                hasChart: true,
            ) {
                Color.clear.frame(height: 160)
            } chart: {
                Color.clear.frame(height: 160)
            } row: { item, state in
                FinishedRow(
                    "Exercise \(item.id)",
                    line: .init(done: "3 × 5", spoken: ""),
                    state: state,
                ) {
                    Color.clear.frame(height: 150)
                }
                .overlay(alignment: .top) {
                    if item.id == 4 {
                        Mark(view: drawn.mark).frame(height: 1)
                    }
                }
                .onChange(of: state.isOpen, initial: true) {
                    drawn.picks[item.id] = state.open
                    if state.isOpen {
                        drawn.open = item.id
                    }
                }
                .onGeometryChange(for: CGRect.self) { $0.frame(in: .global) } action: {
                    drawn.rows[item.id] = $0
                }
            }
            .transaction {
                if !moves {
                    $0.animation = nil
                }
            }
        }
    }

    private func host(
        _ drawn: Drawn,
        moves: Bool = false,
    ) throws -> (window: UIWindow, scroll: UIScrollView) {
        let window = UIWindow.sceneless(
            hosting: UIHostingController(rootView: Host(drawn: drawn, moves: moves)),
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
        scroll.contentOffset.y = 500 - scroll.adjustedContentInset.top
        window.settle()
        let before = try #require(drawn.rows[4])
        drawn.picks[4]?()
        window.settle()
        #expect(drawn.open == 4)
        let after = try #require(drawn.rows[4])
        #expect(abs(after.minY - before.minY) < 0.5)
        #expect(after.height > before.height + 100)
        #expect(abs(scroll.contentSize.height - tall) < 0.5)
    }

    @Test("Opening a row with the chart in sight moves nothing over the list")
    func headerStays() throws {
        let drawn = Drawn()
        let (window, scroll) = try host(drawn)
        scroll.contentOffset.y = 200 - scroll.adjustedContentInset.top
        window.settle()
        let (offset, first) = try (scroll.contentOffset.y, #require(drawn.rows[0]))
        drawn.picks[2]?()
        window.settle()
        #expect(drawn.open == 2)
        #expect(scroll.contentOffset.y == offset)
        #expect(try abs(#require(drawn.rows[0]).minY - first.minY) < 0.5)
    }

    /// The scroll jumps at once as the row over it closes, and the list is drawn from where it
    /// was: animated a second time, that began at the jump's end, 144 pt off here.
    @Test("The tapped row is drawn where it is on every frame of its opening")
    func staysOnEveryFrame() throws {
        let drawn = Drawn()
        let (window, scroll) = try host(drawn, moves: true)
        defer { window.isHidden = true }
        scroll.contentOffset.y = 500 - scroll.adjustedContentInset.top
        window.settle()
        let frames = Frames(of: drawn.mark)
        let before = frames.top
        let offset = scroll.contentOffset.y
        let link = CADisplayLink(target: frames, selector: #selector(Frames.frame(_:)))
        link.add(to: .main, forMode: .common)
        defer { link.invalidate() }
        drawn.picks[4]?()
        let deadline = Date.now.addingTimeInterval(0.5)
        while Date.now < deadline {
            RunLoop.main.run(mode: .default, before: .now.addingTimeInterval(0.005))
        }
        try #require(frames.tops.count >= 12, "Only \(frames.tops.count) frames shown")
        #expect(abs(scroll.contentOffset.y - offset) > 100, "The scroll never jumped")
        let off = frames.tops.map { abs($0 - before) }.max() ?? 0
        #expect(off < 1, "Drawn from \(before), frame by frame, at \(frames.tops)")
    }
}

#endif
