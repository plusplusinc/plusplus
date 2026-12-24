#if os(iOS)
import SwiftUI
import Testing
@testable import DesignSystem

/// What the heart rate button brings up during a workout.
@MainActor
@Suite("A running workout's heart rate")
struct LiveHeartRateSnapshotTests {
    private static let lines = [80.0, 100, 120].map {
        LiveHeartRateTrace.Line("\(Int($0))", beats: $0)
    }

    private static let line = (0 ... 80).map {
        CGPoint(x: Double($0) / 100, y: 100 + 22 * sin(Double($0) / 7))
    }

    private static let marks = [12, 55].enumerated().map { index, place in
        HeartRateTrace.Mark(
            id: index,
            exercise: "Pull-up",
            name: "Pull-up",
            detail: "Set \(index + 1) of 3 · 118 bpm",
            spoken: "",
            at: line[place],
        )
    }

    private static func trace(
        _ line: [CGPoint],
        now: Double,
        isLive: Bool = true,
    ) -> LiveHeartRateTrace {
        LiveHeartRateTrace(
            runs: line.isEmpty ? [] : [line],
            gaps: isLive ? [] : [.init(from: line[line.count - 1], to: now)],
            now: now,
            range: 70 ... 130,
            lines: lines,
            marks: line.count > 55 ? marks : [],
            isLive: isLive,
            rate: nil,
        )
    }

    @Test("Before a reading, the first, going, a set picked, and stopped")
    func chart() {
        let figures = ["low 78", "avg 101", "high 122"]
        let going = Self.trace(Self.line, now: 0.82)
        let view = VStack(spacing: Spacing.lg) {
            LiveHeartRateChart(Self.trace([], now: 0.03), title: "Connecting to your Watch")
            LiveHeartRateChart(Self.trace([CGPoint(x: 0.03, y: 88)], now: 0.05))
            LiveHeartRateChart(going, figures: figures)
            LiveHeartRateChart(going, figures: figures, picked: Self.marks[1])
            LiveHeartRateChart(
                Self.trace(Array(Self.line.prefix(60)), now: 0.95, isLive: false),
                figures: ["last reading 2 min ago"],
            )
        }
        .padding(Spacing.md)
        assertThemedSnapshots(of: view, width: 370, includingLight: true)
    }

    @Test("Why there is none: with a key, and with nothing the app can do")
    func notices() {
        let view = VStack(spacing: Spacing.lg) {
            HeartRateNotice(
                "Your Watch isn't in this workout",
                detail: "Put it on, unlock it, and open PlusPlus there.",
                key: "Try again",
            )
            HeartRateNotice(
                "Your Watch sent no heart rate",
                detail: """
                Wear it snugly, and check that PlusPlus can read heart rate in Apple Health.
                """,
            )
        }
        .padding(Spacing.md)
        assertThemedSnapshots(of: view, width: 370, includingLight: true)
    }
}
#endif
