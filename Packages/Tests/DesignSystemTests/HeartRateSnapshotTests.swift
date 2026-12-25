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

    @Test("Whole, a superset's set picked, one exercise's, a long name's, and hardly moving")
    func chart() {
        let superset = HeartRateTrace.sample(
            ["Pull-up", "Dumbbell bench press", "Kettlebell swing"],
            sets: 5,
            takesTurns: true,
        )
        let plank = HeartRateTrace.sample(["Plank"])
        let long = HeartRateTrace.sample(["Half-kneeling landmine press with rotation"])
        assertThemedSnapshots(
            of: screen {
                HeartRateChart(superset)
                HeartRateChart(superset, picked: superset.marks[7])
                HeartRateChart(plank, picked: plank.marks[0])
                HeartRateChart(long, picked: long.marks[1])
                HeartRateChart(.flatSample)
            },
            width: Self.screenWidth,
            includingLight: true,
        )
    }
}

#endif
