// Runs only where UIKit exists, so `swift test` on macOS compiles it away and stays fast.
#if canImport(UIKit) && !os(watchOS)

import SwiftUI
import Testing
@testable import DesignSystem

@Suite("A finished workout's heart rate chart")
struct HeartRateSnapshotTests {
    private static let screenWidth: CGFloat = 390

    private func screen(@ViewBuilder _ content: () -> some View) -> some View {
        VStack(alignment: .leading, spacing: Spacing.lg, content: content)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(Spacing.md)
            .background(Color.pp(.background))
            // Drawn whole, not as it starts.
            .transformEnvironment(\._accessibilityReduceMotion) { $0 = true }
    }

    @Test("A finger on it: a short name, and a long one that is cut before its set")
    func reading() {
        let trace = HeartRateTrace.sample([
            "Pull-up", "Half-kneeling single-arm landmine press with rotation",
        ])
        assertThemedSnapshots(
            of: screen {
                HeartRateChart(trace, readingAt: 0.2)
                HeartRateChart(trace, readingAt: 0.9)
            },
            width: Self.screenWidth,
            includingLight: true,
        )
    }

    @Test("A workout's, and one that hardly moves")
    func chart() {
        assertThemedSnapshots(
            of: screen {
                HeartRateChart(.sample(["Squat", "Pull-up", "Plank"]))
                HeartRateChart(.flatSample)
            },
            width: Self.screenWidth,
            includingLight: true,
        )
    }
}

#endif
