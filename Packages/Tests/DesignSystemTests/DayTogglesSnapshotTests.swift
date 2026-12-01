// Runs only where UIKit exists, so `swift test` on macOS compiles it away and stays fast.
#if canImport(UIKit) && !os(watchOS)

import Foundation
import SwiftUI
import Testing
@testable import DesignSystem

/// Week's day toggles on their card: Monday first, five days on; above, Tuesday today and on,
/// below, Wednesday today and off, each ringed green inside its circle. At AX5 the seven still
/// fit one row.
@Suite("Day toggles snapshots")
struct DayTogglesSnapshotTests {
    @Test(
        "Days on are cream, days off gray, today ringed green inside, seven to a row at every size",
    )
    func week() {
        var calendar = Calendar(identifier: .gregorian)
        calendar.locale = Locale(identifier: "en_US")
        calendar.firstWeekday = 2
        let view = VStack(spacing: Spacing.md) {
            ForEach([3, 4], id: \.self) { today in
                Card("Days") {
                    DayToggles(
                        days: DayToggles.week(in: calendar),
                        chosen: [2, 3, 5, 6, 7],
                        today: today,
                    ) { _ in }
                        .padding(.vertical, Spacing.md)
                }
            }
        }
        .padding(Spacing.md)
        .background(Color.pp(.background))
        assertThemedSnapshots(of: view, width: 390)
    }
}

#endif
