// Runs only where UIKit exists, so `swift test` on macOS compiles it away and stays fast.
#if canImport(UIKit) && !os(watchOS)

import Foundation
import SwiftUI
import Testing
@testable import DesignSystem

/// The quiet line over a workout the store refuses: at the bottom leading corner, clear of where a
/// floating button sits at the other, wrapping at large text rather than cut short, or at the
/// largest size in the clear space over the current exercise's name.
@Suite("Quiet notice snapshots")
struct QuietNoticeSnapshotTests {
    @Test("The line at the bottom leading corner, beside the floating button's room")
    func notice() {
        assertThemedSnapshots(
            of: Color.pp(.background)
                .quietNotice("Not saving. Your iPhone may be full.", isShown: true)
                .frame(height: 320),
            width: 390,
            includingLight: true,
        )
    }

    @Test("At the largest size, one line over the current exercise's name, touching nothing")
    func underBar() {
        let focus = RowFocus(
            place: SetPlace(word: "Set", number: 3, total: 5),
            figures: [.init(number: "5", unit: "reps"), .init(number: "185", unit: "lb")],
            spokenFigures: "5 reps, 185 pounds",
        )
        assertThemedSnapshots(
            of: RowLabel(title: "Barbell bench press", detail: [], focus: focus)
                // The workout screen's space over the current exercise's name.
                .padding(.top, RailRowMetrics.verticalInset + Spacing.lg)
                .padding(.horizontal, Spacing.md)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(Color.pp(.background))
                .quietNotice(
                    "Not saving. Your iPhone may be full.",
                    isShown: true,
                    hasRoomUnderBar: true,
                ),
            width: 390,
        )
    }
}

#endif
