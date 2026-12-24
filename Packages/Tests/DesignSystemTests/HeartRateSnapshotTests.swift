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

    @Test("The heart rate: whole, one of a superset lit, and lit in its compact form")
    func lit() {
        let superset = HeartRateTrace.sample(
            ["Pull-up", "Dumbbell bench press", "Kettlebell swing"],
            sets: 5,
            takesTurns: true,
        )
        assertThemedSnapshots(
            of: screen {
                HeartRateChart(superset)
                HeartRateChart(superset, lit: "Dumbbell bench press")
                HeartRateChart(superset, lit: "Dumbbell bench press", shrink: 1)
                HeartRateChart(HeartRateTrace.sample(["Plank"]), lit: "Plank")
                HeartRateChart(
                    HeartRateTrace.sample(["Half-kneeling landmine press with rotation"]),
                    lit: "Half-kneeling landmine press with rotation",
                )
            },
            width: Self.screenWidth,
            includingLight: true,
        )
    }

    @Test("The heart rate, hardly moving, and in a small room with a set picked")
    func flatAndSmall() throws {
        let trace = HeartRateTrace.sample(["Pull-up", "Dumbbell bench press"])
        let picked = try #require(trace.mark(nearest: 0.6, of: nil))
        assertThemedSnapshots(
            of: screen {
                HeartRateChart(.flatSample)
                HeartRateChart(trace, picked: picked, height: 60)
                    .frame(width: 340)
            },
            width: Self.screenWidth,
            includingLight: true,
        )
    }
}

#endif
