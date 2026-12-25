// Runs only where UIKit exists, so `swift test` on macOS compiles it away and stays fast.
#if canImport(UIKit) && !os(watchOS)

import SwiftUI
import Testing
@testable import DesignSystem

/// The Time sheet's cards, from plain values.
@MainActor
@Suite("Workout times, drawn")
struct TimeSnapshotTests {
    private static let width: CGFloat = 390

    private func reminder(_ lead: Int, isRefused: Bool = false) -> some View {
        ReminderCard(
            choices: [(0, "Off"), (5, "5 min before"), (10, "10 min before")],
            selection: .constant(lead),
            isRefused: isRefused,
        ) { }
    }

    @Test("A reminder off, ten minutes before, and with notifications refused")
    func reminders() {
        let cards = VStack(spacing: Spacing.sm) {
            reminder(0)
            reminder(10)
            reminder(10, isRefused: true)
        }
        .padding(Spacing.md)
        .sheetGround()
        assertThemedSnapshots(of: cards, width: Self.width, includingLight: true)
    }
}

#endif
