// Runs only where UIKit exists, so `swift test` on macOS compiles it away and stays fast.
#if canImport(UIKit) && !os(watchOS)

import SwiftUI
import Testing
import UIKit
@testable import DesignSystem

/// A finished workout's list in a hosted window, scrolled as a finger would, and turned into the
/// workout and back.
@MainActor
@Suite("A finished workout's list as it scrolls and turns into the workout")
struct FinishedListTests {
    /// What the list last drew, kept out of its state.
    private final class Drawn {
        /// Each row's frame in the window.
        var rows: [Int: CGRect] = [:]
        var isDone = false
    }

    private struct Item: Identifiable {
        let id: Int
    }

    @MainActor @Observable
    final class Turn {
        var isLeaving = false
    }

    private struct Host: View {
        let drawn: Drawn
        let turn: Turn
        var comesBack = false
        let scroll = PageScroll()

        var body: some View {
            FinishedList(
                FinishedRows((0 ..< 20).map(Item.init), links: []),
                // The second one taken out since, and one added.
                plan: FinishedRows(
                    ([0] + (2 ..< 21)).map(Item.init), links: [], done: [],
                ),
                comesBack: comesBack,
                isLeaving: turn.isLeaving,
                scroll: scroll,
            ) { isDone in
                Color.clear.frame(height: 320)
                    .onChange(of: isDone, initial: true) { drawn.isDone = isDone }
            } row: { item, isDone in
                FinishedRow(
                    "Exercise \(item.id)",
                    line: .init(planned: "3 × 5", done: "3 × 5", note: "First time", spoken: ""),
                    isDone: isDone,
                ) { }
                    .onGeometryChange(for: CGRect.self) { $0.frame(in: .global) } action: {
                        drawn.rows[item.id] = $0
                    }
                    .onDisappear { drawn.rows[item.id] = nil }
            }
        }
    }

    private func host(_ host: Host) throws -> (window: UIWindow, scroll: UIScrollView) {
        let window = UIWindow.sceneless(
            hosting: UIHostingController(rootView: host),
            at: .large,
        )
        window.settle()
        return try (window, #require(window.firstScrollView, "No scroll view hosted"))
    }

    /// Runs the frame clock until the rows drawn are `rows`, a turn's end: those going leave with
    /// its last frame. Yields between, for the list's own tasks, which wait while a test holds
    /// the main actor.
    private func turns(_ drawn: Drawn, to rows: Set<Int>) async {
        let deadline = Date.now.addingTimeInterval(3 * FinishedMotion.duration)
        while Set(drawn.rows.keys) != rows, Date.now < deadline {
            runLoopTurns()
            await Task.yield()
        }
        #expect(Set(drawn.rows.keys) == rows)
    }

    private func runLoopTurns() {
        RunLoop.main.run(mode: .default, before: .now.addingTimeInterval(0.01))
    }

    @Test("Scrolling changes no row, and moves each as far as the finger")
    func scrolls() throws {
        let drawn = Drawn()
        let (window, scroll) = try host(Host(drawn: drawn, turn: Turn()))
        let inset = scroll.adjustedContentInset.top
        let start = drawn.rows
        #expect(start.count == 20)
        let end = scroll.contentSize.height - scroll.bounds.height
        for y in stride(from: CGFloat(0), through: end, by: 37) {
            scroll.contentOffset.y = y - inset
            window.settle()
            for (row, frame) in drawn.rows {
                let first = try #require(start[row])
                #expect(abs(frame.height - first.height) < 0.01, "Row \(row) at \(y)")
                #expect(abs(frame.minY - first.minY + y) < 0.01, "Row \(row) at \(y)")
            }
        }
    }

    @Test("It turns into the workout from where it was scrolled, ending at the top with its rows")
    func turnsIntoWorkout() async throws {
        let drawn = Drawn()
        let turn = Turn()
        let (window, scroll) = try host(Host(drawn: drawn, turn: turn))
        defer { window.isHidden = true }
        let top = -scroll.adjustedContentInset.top
        scroll.contentOffset.y = top + 200
        window.settle()
        turn.isLeaving = true
        await turns(drawn, to: Set([0] + (2 ..< 21)))
        #expect(drawn.isDone == false)
        #expect(abs(scroll.contentOffset.y - top) < 0.5)
    }

    @Test("Should the workout not open after all, it ends as what was done")
    func putsBack() async throws {
        let drawn = Drawn()
        let turn = Turn()
        let (window, _) = try host(Host(drawn: drawn, turn: turn))
        defer { window.isHidden = true }
        turn.isLeaving = true
        await turns(drawn, to: Set([0] + (2 ..< 21)))
        turn.isLeaving = false
        await turns(drawn, to: Set(0 ..< 20))
        #expect(drawn.isDone == true)
    }

    @Test("Back from the workout, it ends as what was done")
    func turnsBack() async throws {
        let drawn = Drawn()
        let (window, _) = try host(Host(drawn: drawn, turn: Turn(), comesBack: true))
        defer { window.isHidden = true }
        await turns(drawn, to: Set(0 ..< 20))
        #expect(drawn.isDone == true)
    }
}

#endif
