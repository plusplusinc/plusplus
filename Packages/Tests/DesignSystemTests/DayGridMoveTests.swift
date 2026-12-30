// Runs only where UIKit exists, so `swift test` on macOS compiles it away and stays fast.
#if canImport(UIKit) && !os(watchOS)

import SwiftUI
import Testing
import UIKit
@testable import DesignSystem

/// Log's calendar rising as its only workout is deleted: today's square loses its fill in the
/// update that moves the grid. The number, whose color changes with the fill, ran ahead of the
/// grid,
/// out of its square and over what was above.
@MainActor
@Suite("Day grid moves")
struct DayGridMoveTests {
    @Observable
    final class Log {
        var hasWorkout = true
    }

    private struct Host: View {
        static let room: CGFloat = 200

        let log: Log

        var body: some View {
            ScrollView {
                VStack(spacing: 0) {
                    Color.clear.frame(height: log.hasWorkout ? Self.room : 0)
                    DayGrid(initials: [], weeks: [[
                        DayGrid.Square(
                            id: .distantPast,
                            number: "24",
                            isDone: log.hasWorkout,
                            isToday: true,
                            isShown: true,
                            spoken: "Today",
                        ),
                    ]])
                    .frame(width: 60)
                }
                .animation(.linear(duration: 1.5), value: log.hasWorkout)
            }
            .ignoresSafeArea()
            // Asks for every display frame: without one asking, this window drew none of the move.
            .background { TimelineView(.animation) { _ in Color.clear } }
        }
    }

    /// The stretches down the window where anything is drawn, faint included, in points.
    private func drawn(in window: UIWindow) throws -> [ClosedRange<Int>] {
        let width = Int(window.bounds.width)
        let height = Int(window.bounds.height)
        var alpha = [UInt8](repeating: 0, count: width * height)
        try alpha.withUnsafeMutableBytes { raw in
            let context = try #require(CGContext(
                data: raw.baseAddress,
                width: width,
                height: height,
                bitsPerComponent: 8,
                bytesPerRow: width,
                space: CGColorSpaceCreateDeviceGray(),
                bitmapInfo: CGImageAlphaInfo.alphaOnly.rawValue,
            ))
            context.translateBy(x: 0, y: CGFloat(height))
            context.scaleBy(x: 1, y: -1)
            window.layer.render(in: context)
        }
        return Coverage.runs((0 ..< height).filter { y in
            alpha[(y * width) ..< ((y + 1) * width)].contains { $0 > 16 }
        })
    }

    @Test("Today's number stays in its square as the grid rises and the day loses its workout")
    func numberStaysInItsSquare() throws {
        let log = Log()
        let host = UIHostingController(rootView: Host(log: log))
        host.view.backgroundColor = .clear
        let window = UIWindow.sceneless(hosting: host, at: .large)
        window.overrideUserInterfaceStyle = .dark
        defer { window.isHidden = true }
        window.settle()
        let start = try #require(drawn(in: window).first?.lowerBound)

        log.hasWorkout = false
        window.settle()
        // Read once the grid is drawn partway, well short of where it is going, where the number
        // would sit in its square again. On the real clock: on a `SteppedClock`'s animation the
        // number kept to its square without the fix.
        let partway = start - Int(Host.room * 0.95) ... start - Int(Host.room / 2)
        var runs = try drawn(in: window)
        let deadline = Date.now.addingTimeInterval(3)
        while (runs.last?.lowerBound ?? 0) > partway.upperBound, Date.now < deadline {
            RunLoop.main.run(mode: .default, before: .now.addingTimeInterval(0.005))
            runs = try drawn(in: window)
        }
        let top = try #require(runs.last?.lowerBound)
        try #require(
            partway.contains(top),
            "the grid was never drawn partway: its top went from \(start) to \(top)",
        )
        #expect(runs.count == 1, "drawn at \(runs), apart from the square at \(top)")
    }
}

#endif
