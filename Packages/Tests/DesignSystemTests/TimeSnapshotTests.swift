// Runs only where UIKit exists, so `swift test` on macOS compiles it away and stays fast.
#if canImport(UIKit) && !os(watchOS)

import SwiftUI
import Testing
@testable import DesignSystem

/// When workouts start, from plain values: the times under Routine's days, and the Time sheet's
/// cards.
@MainActor
@Suite("Workout times, drawn")
struct TimeSnapshotTests {
    private static let width: CGFloat = 390
    private static let us = Locale(identifier: "en_US")

    private static let week: [DayToggles.Day] = {
        var calendar = Calendar(identifier: .gregorian)
        calendar.locale = us
        return DayToggles.week(in: calendar)
    }()

    /// The days' toggles over `times`, in minutes after midnight, as on Routine, but on a band
    /// that shows the room they take.
    private func days(_ times: [Int: Int], locale: Locale = Self.us) -> some View {
        VStack(spacing: Spacing.sm) {
            DayToggles(days: Self.week, chosen: Set(times.keys), today: 5) { _ in }
            DayTimes(
                days: Self.week,
                times: times.mapValues { ClockTime(minutes: $0, locale: locale) },
            ) { }
                .background(Color.pp(.surface))
        }
        .environment(\.locale, locale)
    }

    private func page(_ content: some View) -> some View {
        content.padding(Spacing.md).background(Color.pp(.background))
    }

    /// A tile for each day, the first picked, on the card's fill. Not the whole Time card: drawn
    /// with no screen, a `UIPickerView`'s rows fall over each other and its fade turns solid. What
    /// the wheel does is `ClockWheelTests`'.
    private var dayTiles: some View {
        let days = Self.week.map { day in
            DayTile(
                id: day.weekday,
                short: String(day.name.prefix(3)),
                name: day.name,
                time: ClockTime(minutes: day.weekday == 7 ? 540 : 775, locale: Self.us),
            )
        }
        return DayTiles(days: days, picked: .constant(days.first?.id))
            .padding(ValueRowFill.controlInset)
            .valueRowFill()
            .environment(\.locale, Self.us)
    }

    private func reminder(_ lead: Int, isRefused: Bool = false) -> some View {
        ReminderCard(
            choices: [(0, "Off"), (5, "5 min before"), (10, "10 min before")],
            selection: .constant(lead),
            isRefused: isRefused,
        ) { }
    }

    private func onSheet(_ content: some View) -> some View {
        content.padding(Spacing.md).sheetGround()
    }

    @Test("Times centered under their days, none under a day off, and with none on, as much room")
    func underDays() {
        let rows = VStack(spacing: Spacing.lg) {
            days([2: 1080, 3: 420, 5: 1080, 6: 1080, 7: 540])
            days([:])
            days([2: 1080, 3: 420], locale: Locale(identifier: "en_GB"))
        }
        assertThemedSnapshots(of: page(rows), width: Self.width, includingLight: true)
    }

    @Test("Seven of the widest time fit the narrowest phone, apart, one size with a short one")
    func sevenOnTheNarrowest() {
        let widest = Dictionary(uniqueKeysWithValues: (1 ... 7).map { ($0, $0 == 7 ? 540 : 775) })
        assertThemedSnapshots(of: page(days(widest)), width: 375)
    }

    @Test("A tile a day, the picked one filled, seven to a line or three")
    func tiles() {
        assertThemedSnapshots(of: onSheet(dayTiles), width: 375, includingLight: true)
    }

    @Test("A reminder off, ten minutes before, and with notifications refused")
    func reminders() {
        let cards = VStack(spacing: Spacing.sm) {
            reminder(0)
            reminder(10)
            reminder(10, isRefused: true)
        }
        assertThemedSnapshots(of: onSheet(cards), width: Self.width, includingLight: true)
    }

    @Test("VoiceOver reads the times as one button, each day by full name, and with none, nothing")
    func timesSpoken() throws {
        let times = days([3: 420, 7: 540]).frame(width: Self.width)
        let node = try #require(
            AccessibilityTree.nodes(of: times).first { $0.accessibilityLabel == "Time" },
        )
        #expect(node.accessibilityTraits.contains(.button))
        #expect(node.accessibilityValue?.replacing("\u{A0}", with: " ")
            == "Tuesday 7:00 AM, Saturday 9:00 AM")
        let none = try AccessibilityTree.nodes(of: days([:]).frame(width: Self.width))
        #expect(!none.contains { $0.accessibilityLabel == "Time" })
    }

    @Test("VoiceOver reads a tile as its day and time, the picked one selected")
    func tilesSpoken() throws {
        let nodes = try AccessibilityTree.nodes(of: dayTiles.frame(width: Self.width))
        let sunday = try #require(nodes.first { $0.accessibilityLabel == "Sunday" })
        let monday = try #require(nodes.first { $0.accessibilityLabel == "Monday" })
        #expect(sunday.accessibilityValue == "12:55\u{A0}PM")
        #expect(sunday.accessibilityTraits.contains(.selected))
        #expect(!monday.accessibilityTraits.contains(.selected))
    }
}

#endif
