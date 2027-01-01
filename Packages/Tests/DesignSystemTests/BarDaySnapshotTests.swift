// Runs only where UIKit exists, so `swift test` on macOS compiles it away and stays fast.
#if canImport(UIKit) && !os(watchOS)

import SwiftUI
import Testing
import UIKit
@testable import DesignSystem

/// The bar's row: a workout's day (`BarDay`) beside the last button (`BarEnd`).
@Suite("The day in the bar, drawn")
@MainActor
struct BarDaySnapshotTests {
    /// The narrowest iPhone's, between ++ and •••.
    private static let narrowRoom: CGFloat =
        375 - 2 * (Spacing.md + BarEnd.gap) - 52 - Touch.minimum

    private func day(
        _ face: BarDay.Face,
        detail: String? = nil,
        hasMenu: Bool = true,
    ) -> BarDay {
        BarDay(
            face,
            detail: detail,
            spoken: "",
            menu: hasMenu ? WorkoutMenu(next: .notScheduled) : nil,
        )
    }

    private var longest: BarDay {
        day(.init(.coming("Wednesday, Dec 16")), detail: "12:30 PM")
    }

    private func hosted(_ view: some View) -> UIHostingController<some View> {
        UIHostingController(rootView: view)
    }

    @Test("Each day in its color, a finished one's, and one whose workout is gone, no menu")
    func states() {
        let days = VStack(alignment: .trailing) {
            day(.init(.up("Today")), detail: "6 PM")
            day(.init(.coming("Thursday")))
            day(.init(.notScheduled))
            day(.init(done: "Thu, Dec 24"))
            day(.init(done: "Thu, Dec 24"), detail: "42m", hasMenu: false)
        }
        .padding(Spacing.md)
        .background(Color.pp(.background))
        assertThemedSnapshots(of: days, width: 300, includingLight: true)
    }

    @Test("A day drops its clock time, never its words, as the room narrows")
    func narrows() {
        let days = VStack(alignment: .trailing) {
            ForEach([300, 60] as [CGFloat], id: \.self) { width in
                day(.init(.up("Today")), detail: "12:30 PM")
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

    @Test("Its words ask for whole points, so the menu's button never drops the time for a hair")
    func asksForWholePoints() {
        for time in ["6 AM", "7:15 AM", "12:55 PM"] {
            let size = hosted(day(
                .init(.up("Today")),
                detail: time,
                hasMenu: false,
            ))
            .sizeThatFits(in: CGSize(width: 400, height: 100))
            #expect(size.width == size.width.rounded(), "\(time)")
        }
    }

    @Test("The item is as wide as what shows in it")
    func itemWidth() {
        #expect(BarEnd.width(day: 148, last: 44, beside: 44) == 192)
        #expect(BarEnd.width(day: 118, last: 44, beside: 0) == 118)
        #expect(BarEnd.width(day: nil, last: 91, beside: 44) == 91)
        #expect(BarEnd.width(day: 0, last: 44, beside: 44) == 44)
    }
}

#endif
