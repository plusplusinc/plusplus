// Runs only where UIKit exists, so `swift test` on macOS compiles it away and stays fast.
#if canImport(UIKit) && !os(watchOS)

import Foundation
import SwiftUI
import Testing
@testable import DesignSystem

/// A subroutine's day toggles on its card: Monday first, five days on; on top, Tuesday today and
/// on, then Wednesday today and off, then Monday today at the leading end, each ringed green
/// outside its circle, the strip inside the ring the card's own ground. At AX5 the seven still fit
/// one row.
@Suite("Day toggles snapshots")
struct DayTogglesSnapshotTests {
    private let days: [DayToggles.Day] = {
        var calendar = Calendar(identifier: .gregorian)
        calendar.locale = Locale(identifier: "en_US")
        calendar.firstWeekday = 2
        return DayToggles.week(in: calendar)
    }()

    private func page() -> some View {
        Card {
            ForEach([3, 4, 2], id: \.self) { today in
                DayToggles(
                    days: days,
                    chosen: [2, 3, 5, 6, 7],
                    today: today,
                ) { _ in }
                    .padding(.vertical, Spacing.sm + Spacing.xs)
            }
        }
        .onSnapshotScreen()
    }

    @Test(
        "Days on are cream, days off gray, today ringed green outside, seven a row at every size",
    )
    func week() {
        assertThemedSnapshots(of: page(), width: 390, includingLight: true)
    }

    @Test("On Void, the strip inside today's ring is the card's, a step off the black")
    func void() {
        assertThemedSnapshots(
            of: page().environment(\.isVoid, true),
            width: 390,
            atLargestSize: false,
        )
    }
}

#endif
