// Runs only where UIKit exists, so `swift test` on macOS compiles it away and stays fast.
#if canImport(UIKit) && !os(watchOS)

import Foundation
import SwiftUI
import Testing
@testable import DesignSystem

/// Week's day toggles: Monday first, five days on, Wednesday today and off, ringed. At AX5 the
/// seven still fit one row.
@Suite("Day toggles snapshots")
struct DayTogglesSnapshotTests {
    @Test("Days on are cream, days off gray, today ringed, seven to a row at every size")
    func week() {
        var calendar = Calendar(identifier: .gregorian)
        calendar.locale = Locale(identifier: "en_US")
        calendar.firstWeekday = 2
        let view = DayToggles(
            days: DayToggles.week(in: calendar),
            chosen: [2, 3, 5, 6, 7],
            today: 4,
        ) { _ in }
            .padding(Spacing.md)
            .background(Color.pp(.background))
        assertThemedSnapshots(of: view, width: 390)
    }
}

#endif
