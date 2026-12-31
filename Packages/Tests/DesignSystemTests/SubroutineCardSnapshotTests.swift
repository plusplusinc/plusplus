// Runs only where UIKit exists, so `swift test` on macOS compiles it away and stays fast.
#if canImport(UIKit) && !os(watchOS)

import SwiftUI
import Testing
@testable import DesignSystem

/// A subroutine's card, from plain values, with names as long as the maintainer's, and the row
/// that adds one.
@MainActor
@Suite("Subroutine cards, drawn")
struct SubroutineCardSnapshotTests {
    private static let us = Locale(identifier: "en_US")

    private static let week: [DayToggles.Day] = {
        var calendar = Calendar(identifier: .gregorian)
        calendar.locale = us
        return DayToggles.week(in: calendar)
    }()

    /// Today is Wednesday; `times` are in minutes after midnight, by weekday number.
    private func card(
        _ name: String,
        times: [Int: Int],
        shuffle: Binding<Bool>? = nil,
        @ViewBuilder rows: () -> some View,
    ) -> some View {
        SubroutineCard(
            name,
            days: Self.week,
            chosen: Set(times.keys),
            today: 4,
            times: times.mapValues { ClockTime(minutes: $0, locale: Self.us) },
            shuffle: shuffle,
            toggleDay: { _ in },
            hasRows: true,
            setTime: { },
            rename: { },
            delete: { },
            addWorkout: { },
            rows: rows,
        )
        .environment(\.locale, Self.us)
        .onSnapshotScreen()
    }

    private static func shape(_ length: String) -> WorkoutRow.Shape {
        .init(
            length: length,
            kind: "Strength",
            equipment: ["Dumbbells", "Pull-up bar"],
            segments: [("Chest", 0.5), ("Back", 0.3), ("Core", 0.2)],
            fill: 0.7,
        )
    }

    private var longNames: some View {
        card(
            "Before the kids are up, on the good days",
            times: [2: 420, 3: 420, 4: 420, 5: 420, 7: 775],
            shuffle: .constant(true),
        ) {
            SubroutineRow(
                "Don\u{2019}t feel like an old man yet, part two",
                next: .up("Today"),
                shape: Self.shape("105 min"),
            )
            SubroutineRow(
                "Throwing my kids up in the air",
                next: .coming("Thursday"),
                shape: Self.shape("5 min"),
            )
            SubroutineRow(
                "Foundation builder",
                next: .coming("Saturday"),
                shape: Self.shape("30 min"),
            )
        }
    }

    @Test("Names on one line, minutes trailing, Today green, no grips under Shuffle")
    func longNamesShuffled() {
        assertThemedSnapshots(of: longNames, width: 390, includingLight: true)
    }

    @Test("Just added: no room for times, no rows, one line over Add workout")
    func justAdded() {
        assertThemedSnapshots(of: card("Morning", times: [:]) { }, width: 390)
    }

    @Test("Add subroutine, a card of its own")
    func addSubroutine() {
        assertThemedSnapshots(of: AddSubroutineButton { }.onSnapshotScreen(), width: 390)
    }

    @Test("On Void, the card rises a step off the black, the strip inside today's ring with it")
    func void() {
        assertThemedSnapshots(
            of: longNames.environment(\.isVoid, true),
            width: 390,
            atLargestSize: false,
        )
    }
}

#endif
