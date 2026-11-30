// Runs only where UIKit exists, so `swift test` on macOS compiles it away and stays fast.
#if canImport(UIKit) && !os(watchOS)

import DesignSystem
import SwiftUI
import Testing

/// A bar's title in `BalancedLines`, at the room a workout's bar leaves it between End and the
/// time: its lines about the same length once it wraps.
@Suite("Balanced lines")
struct BalancedLinesSnapshotTests {
    /// About the room between End and the time on an iPhone 17.
    private static let room: CGFloat = 180

    private func title(_ name: String) -> some View {
        BalancedLines {
            Text(name)
                .lineLimit(2)
                .minimumScaleFactor(0.8)
                .multilineTextAlignment(.center)
            Text(name)
                .hidden()
        }
        .font(.ppInlineTitle)
        .foregroundStyle(.pp(.textPrimary))
        .fixedSize(horizontal: false, vertical: true)
        .frame(width: Self.room)
        .padding(Spacing.sm)
        .background(Color.pp(.background))
    }

    @Test("A name that fits stays on one line")
    func oneLine() {
        assertThemedSnapshots(of: title("Leg day"), width: 400)
    }

    @Test("A name that wraps breaks into two lines of about the same length")
    func twoLines() {
        assertThemedSnapshots(of: title("Upper body push and pull day"), width: 400)
    }

    @Test("A name too long for two lines keeps the room's width, shrunk and cut at its end")
    func tooLong() {
        assertThemedSnapshots(
            of: title("Half-kneeling single-arm landmine press with rotation day"),
            width: 400,
        )
    }
}

#endif
