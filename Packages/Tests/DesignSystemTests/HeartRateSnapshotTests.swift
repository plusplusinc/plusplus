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

    /// Scrolled so that the second of three rows shows, and half of the third.
    private static let scrolled: HeartRateLight = {
        let light = HeartRateLight()
        light.show(RowsOnScreen(top: 1, bottom: 2.5, blend: 1))
        return light
    }()

    @Test("Whole, scrolled, one open, one of a superset, a workout of one, and hardly moving")
    func chart() {
        let trace = HeartRateTrace.sample(["Squat", "Pull-up", "Plank"])
        let superset = HeartRateTrace.sample(
            ["Pull-up", "Dumbbell bench press", "Kettlebell swing"],
            sets: 5,
            takesTurns: true,
        )
        assertThemedSnapshots(
            of: screen {
                HeartRateChart(trace)
                HeartRateChart(trace, light: Self.scrolled)
                // Whatever the scroll.
                HeartRateChart(trace, open: "Pull-up", light: Self.scrolled)
                HeartRateChart(superset, open: "Dumbbell bench press")
                HeartRateChart(.sample(["Plank"]), open: "Plank")
                HeartRateChart(.flatSample)
            },
            width: Self.screenWidth,
            includingLight: true,
        )
    }
}

#endif
