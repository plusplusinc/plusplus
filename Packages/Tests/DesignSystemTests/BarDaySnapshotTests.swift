// Runs only where UIKit exists, so `swift test` on macOS compiles it away and stays fast.
#if canImport(UIKit) && !os(watchOS)

import SwiftUI
import Testing
import UIKit
@testable import DesignSystem

/// The bar's middle (`BarRow`): a workout's day and length (`BarDay`), and its name.
@Suite("The day and length in the bar, drawn")
@MainActor
struct BarDaySnapshotTests {
    /// The narrowest iPhone's, between ++ and •••.
    private static let narrowRoom: CGFloat = 375 - 2 * (Spacing.md + 12) - 52 - Touch.minimum

    private func coming(_ next: WorkoutRow.Next) -> FinishedDay {
        FinishedDay(day: "", spoken: "", turnsTo: next, menu: WorkoutMenu(next: next))
    }

    private var longest: BarDay {
        BarDay(
            coming(.coming("Wednesday, Dec 16, 12:30 PM")),
            short: coming(.coming("Wednesday, Dec 16")),
            length: "105 min",
        )
    }

    @Test("Each day in its color, a finished one's, and one whose workout is gone, no menu")
    func states() {
        let days = VStack(alignment: .trailing, spacing: 0) {
            BarDay(coming(.up("Today, 6:00 PM")), length: "45 min")
            BarDay(coming(.coming("Thursday")), length: "45 min")
            BarDay(coming(.doneToday), length: "45 min")
            BarDay(coming(.notScheduled), length: nil)
            BarDay(
                FinishedDay(day: "Thu, Dec 24", spoken: "", menu: WorkoutMenu(next: .doneToday)),
                length: "42 min",
            )
            BarDay(FinishedDay(day: "Thu, Dec 24", spoken: ""), length: "42 min")
        }
        .padding(Spacing.md)
        .background(Color.pp(.background))
        assertThemedSnapshots(of: days, width: 300, includingLight: true)
    }

    @Test("The longest day drops its time, then its length, as the room narrows")
    func narrows() {
        let days = VStack(alignment: .trailing, spacing: 0) {
            ForEach([370, 280, 200] as [CGFloat], id: \.self) { longest.frame(width: $0) }
        }
        .background(Color.pp(.background))
        assertThemedSnapshots(of: days, width: 390, atLargestSize: false)
    }

    @Test("At the largest text the longest day keeps to the narrowest iPhone's room")
    func fitsNarrowPhone() {
        let day = UIHostingController(rootView: longest.dynamicTypeSize(.accessibility5))
        let size = day.sizeThatFits(in: CGSize(width: Self.narrowRoom, height: 100))
        #expect(size.width <= Self.narrowRoom)
    }

    @Test("The name goes to the screen's middle, only as far as its room lets it", arguments: [
        (wanted: 10.0, slack: 40.0, moved: 10.0),
        (-60, 40, -40),
        (60, 40, 40),
        (10, 0, 0),
    ])
    func centers(wanted: CGFloat, slack: CGFloat, moved: CGFloat) {
        #expect(BarRow.shift(wanted, slack: slack) == moved)
    }
}

#endif
