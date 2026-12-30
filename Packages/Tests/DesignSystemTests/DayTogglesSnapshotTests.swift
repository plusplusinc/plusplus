// Runs only where UIKit exists, so `swift test` on macOS compiles it away and stays fast.
#if canImport(UIKit) && !os(watchOS)

import Foundation
import SwiftUI
import Testing
@testable import DesignSystem

/// Routine's day toggles on the page's ground, over a card to show they span its outer edges:
/// Monday first, five days on; on top, Tuesday today and on, then Wednesday today and off, then
/// Monday today at the leading end, each ringed green outside its circle. At AX5 the seven still
/// fit one row.
@Suite("Day toggles snapshots")
struct DayTogglesSnapshotTests {
    private let days: [DayToggles.Day] = {
        var calendar = Calendar(identifier: .gregorian)
        calendar.locale = Locale(identifier: "en_US")
        calendar.firstWeekday = 2
        return DayToggles.week(in: calendar)
    }()

    private func page() -> some View {
        VStack(spacing: Spacing.lg) {
            ForEach([3, 4, 2], id: \.self) { today in
                DayToggles(
                    days: days,
                    chosen: [2, 3, 5, 6, 7],
                    today: today,
                ) { _ in }
            }
            Card("Workouts") {
                Text("Workouts").padding(.vertical, Spacing.md)
            }
        }
        .padding(Spacing.md)
        .background(Color.pp(.background))
    }

    @Test(
        "Days on are cream, days off gray, today ringed green outside, seven a row at every size",
    )
    func week() {
        assertThemedSnapshots(of: page(), width: 390, includingLight: true)
    }

    @Test("On Void's black, the strip inside today's ring is black too")
    func void() {
        assertThemedSnapshots(
            of: page().environment(\.isVoid, true),
            width: 390,
            atLargestSize: false,
        )
    }

    @Test("On a card, the strip inside today's ring is the card's ground, day on or off")
    func onCard() {
        let card = Card {
            ForEach([3, 4], id: \.self) { today in
                DayToggles(
                    days: days,
                    chosen: [2, 3, 5, 6, 7],
                    today: today,
                    ground: .well,
                ) { _ in }
                    .padding(.vertical, Spacing.md)
            }
        }
        assertThemedSnapshots(
            of: card.onSnapshotScreen(),
            width: 390,
            includingLight: true,
            atLargestSize: false,
        )
    }
}

#endif
