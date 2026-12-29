// Runs only where UIKit exists, so `swift test` on macOS compiles it away and stays fast.
#if canImport(UIKit) && !os(watchOS)

import SwiftUI
import Testing
import UIKit
@testable import DesignSystem

/// The bar's row: a workout's day and length (`BarDay`) beside the last button (`BarEnd`), and
/// the room its name has (`BarTitleRoom`).
@Suite("The day and length in the bar, drawn")
@MainActor
struct BarDaySnapshotTests {
    /// The narrowest iPhone's, between ++ and •••.
    private static let narrowRoom: CGFloat =
        375 - 2 * (Spacing.md + BarEnd.gap) - 52 - Touch.minimum

    private func day(
        _ face: BarDay.Face,
        time: String? = nil,
        length: String? = "45 min",
        hasMenu: Bool = true,
    ) -> BarDay {
        BarDay(
            face,
            time: time,
            length: length,
            spoken: "",
            menu: hasMenu ? WorkoutMenu(next: .notScheduled) : nil,
        )
    }

    private var longest: BarDay {
        day(.init(.coming("Wednesday, Dec 16")), time: "12:30 PM", length: "1 hr 45 min")
    }

    private func hosted(_ view: some View) -> UIHostingController<some View> {
        UIHostingController(rootView: view)
    }

    @Test("Each day in its color, a finished one's, and one whose workout is gone, no menu")
    func states() {
        let days = VStack(alignment: .trailing) {
            day(.init(.up("Today")), time: "6:00 PM")
            day(.init(.coming("Thursday")))
            day(.init(.doneToday))
            day(.init(.notScheduled), length: nil)
            day(.init(done: "Thu, Dec 24"), length: "42 min")
            day(.init(done: "Thu, Dec 24"), length: "42 min", hasMenu: false)
        }
        .padding(Spacing.md)
        .background(Color.pp(.background))
        assertThemedSnapshots(of: days, width: 300, includingLight: true)
    }

    @Test("A day drops its clock time, never its length, as the room narrows")
    func narrows() {
        let days = VStack(alignment: .trailing) {
            ForEach([300, 150] as [CGFloat], id: \.self) { width in
                day(.init(.up("Today")), time: "12:30 PM", length: "1 hr 45 min")
                    .frame(width: width)
            }
        }
        .padding(Spacing.md)
        .background(Color.pp(.background))
        assertThemedSnapshots(of: days, width: 390, atLargestSize: false)
    }

    @Test("At the largest text the longest day keeps to the narrowest iPhone's room")
    func fitsNarrowPhone() {
        let size = hosted(longest.dynamicTypeSize(.accessibility5))
            .sizeThatFits(in: CGSize(width: Self.narrowRoom, height: 100))
        #expect(size.width <= Self.narrowRoom)
    }

    @Test("The day is as tall as its neighbors, at every text size", arguments: [
        DynamicTypeSize.large, .xLarge, .accessibility5,
    ])
    func isAsTallAsItsNeighbors(size: DynamicTypeSize) {
        let drawn = hosted(longest.dynamicTypeSize(size))
            .sizeThatFits(in: CGSize(width: 400, height: 100))
        #expect(drawn.height == Touch.minimum)
    }

    @Test("The item is as wide as what shows in it")
    func itemWidth() {
        #expect(BarEnd.width(day: 148, last: 44, beside: 44) == 148 + BarEnd.gap + 44)
        #expect(BarEnd.width(day: 118, last: 44, beside: 0) == 118)
        #expect(BarEnd.width(day: nil, last: 91, beside: 44) == 91)
        #expect(BarEnd.width(day: 0, last: 44, beside: 44) == 44)
    }

    @Test("The name goes to the screen's middle, only as far as its room lets it", arguments: [
        (width: 100.0, middle: 201.0),
        (230, 201),
        // From the wider button, 16 + 52 + 12, to the narrower, 402 - 16 - 44 - 12.
        (250, 205),
        (400, 205),
    ])
    func centers(width: CGFloat, middle: CGFloat) {
        let room = BarTitleRoom(screenWidth: 402, leading: 52, trailing: 44)
        #expect(room.width == 250)
        #expect(room.middle(for: width) == middle)
    }
}

#endif
