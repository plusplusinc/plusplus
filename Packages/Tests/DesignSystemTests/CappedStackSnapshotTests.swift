// Runs only where UIKit exists, so `swift test` on macOS compiles it away and stays fast.
#if canImport(UIKit) && !os(watchOS)

import SwiftUI
import Testing
@testable import DesignSystem

/// Two columns 300 tall, each a line above, twelve rows in a scroll view, and a line below: on
/// the left, the rows capped to what the lines leave, so "Below" sits at the column's foot; on
/// the right, with a least the lines would leave it under, not capped, all twelve rows shown and
/// "Below" past the height.
@Suite("Capped stack snapshots")
struct CappedStackSnapshotTests {
    private func column(minimum: CGFloat) -> some View {
        CappedStack(height: 300, minimum: minimum) {
            Text("Above").padding(Spacing.sm)
            ScrollView {
                VStack(spacing: Spacing.sm) {
                    ForEach(0 ..< 12) { Text("Row \($0 + 1)") }
                }
                .frame(maxWidth: .infinity)
            }
            .background(Color.pp(.well))
            .capped()
            Text("Below").padding(Spacing.sm)
        }
        .foregroundStyle(.pp(.textPrimary))
        .frame(maxHeight: .infinity, alignment: .top)
        .overlay(alignment: .top) {
            // The height the column is capped to.
            Rectangle().fill(.pp(.accent)).frame(height: 1).offset(y: 300)
        }
    }

    @Test("Capped to what the rest leaves, and not capped where that is under the least")
    func cappedAndNot() {
        // Fixed lengths, not text sizes, decide here: the largest size would only show the
        // rows wrapping.
        assertThemedSnapshots(
            of: HStack(alignment: .top, spacing: Spacing.md) {
                column(minimum: 90)
                column(minimum: 250)
            }
            .padding(Spacing.md)
            .background(Color.pp(.background)),
            width: 390,
            atLargestSize: false,
        )
    }
}

#endif
