// Runs only where UIKit exists, so `swift test` on macOS compiles it away and stays fast.
#if canImport(UIKit) && !os(watchOS)

import SwiftUI
import Testing
@testable import DesignSystem

/// The Time sheet's Calendar card, from plain values.
@MainActor
@Suite("The Calendar card, drawn")
struct CalendarCardSnapshotTests {
    @Test("Off, on, and with access refused")
    func cards() {
        let cards = VStack(spacing: Spacing.sm) {
            CalendarCard(isOn: .constant(false), isRefused: false) { }
            CalendarCard(isOn: .constant(true), isRefused: false) { }
            CalendarCard(isOn: .constant(false), isRefused: true) { }
        }
        .padding(Spacing.md)
        .sheetGround()
        assertThemedSnapshots(of: cards, width: 390, includingLight: true)
    }
}

#endif
