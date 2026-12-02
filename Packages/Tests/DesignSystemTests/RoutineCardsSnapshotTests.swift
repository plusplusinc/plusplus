// Runs only where UIKit exists, so `swift test` on macOS compiles it away and stays fast.
#if canImport(UIKit) && !os(watchOS)

import SwiftUI
import Testing
@testable import DesignSystem

/// Routine's last two cards and the schedule's wheel under them, from plain values, with names
/// as long as the maintainer's: the workouts' rows on a card with no caption, Loop and Shuffle,
/// each saying what it does, and under "Preview" the schedule's rows alone, since the system's
/// wheel draws flat under a white mask in a snapshot. On Void's black the cards rise a step instead
/// of sinking.
@Suite("Routine's cards, drawn")
struct RoutineCardsSnapshotTests {
    private static let old = "Don\u{2019}t feel like an old man yet"
    private static let kids = "Throwing my kids up in the air"
    private static let foundation = "Foundation builder"

    private static let rows: [ScheduleWheel.Row] = {
        let days = [
            ("Sat", "Nov 28", "Saturday, November 28"),
            ("Mon", "Nov 30", "Monday, November 30"),
            ("Tue", "Dec 1", "Tuesday, December 1"),
            ("Thu", "Dec 3", "Thursday, December 3"),
            ("Fri", "Dec 4", "Friday, December 4"),
        ]
        let names = [foundation, old, kids, foundation, old]
        return days.indices.map { index in
            .init(
                weekday: days[index].0,
                monthDay: days[index].1,
                spokenDate: days[index].2,
                workout: names[index],
                kind: index < 2 ? .done : index == 2 ? .today : .coming,
            )
        }
    }()

    private func page() -> some View {
        VStack(spacing: Spacing.md) {
            Card("Workouts") {
                OrderRow(
                    place: 1,
                    title: Self.old,
                    next: .up("Up today"),
                    shape: WorkoutRow.Shape(
                        length: "35 min",
                        kind: "Strength",
                        equipment: ["Dumbbells", "Bench"],
                        segments: [("Legs", 0.4), ("Chest", 0.3), ("Back", 0.3)],
                        fill: 1,
                    ),
                )
                OrderRow(
                    place: 2,
                    title: Self.kids,
                    shape: WorkoutRow.Shape(
                        length: "25 min",
                        kind: "Strength",
                        equipment: ["Dumbbells"],
                        segments: [("Shoulders", 0.6), ("Legs", 0.4)],
                        fill: 0.72,
                    ),
                )
            }
            Card("Order") {
                OptionRow("Loop", detail: "Repeats the workouts in order", isChosen: true) { }
                OptionRow(
                    "Shuffle",
                    detail: "Picks the next workout automatically",
                    isChosen: false,
                    isLast: true,
                ) { }
            }
            VStack(alignment: .leading, spacing: Spacing.sm) {
                PageCaption("Preview")
                    .padding(.horizontal, Spacing.md)
                ScheduleWheel(Self.rows, resting: 2, isRowsAlone: true)
            }
        }
        .padding(Spacing.md)
        .background(Color.pp(.background))
    }

    @Test("Under its caption, two lines a day: done dates purple, today's green, names whole")
    func schedule() {
        assertThemedSnapshots(of: page(), width: 390)
    }

    @Test("On Void, the cards rise a step off the black")
    func void() {
        assertThemedSnapshots(
            of: page().environment(\.isVoid, true),
            width: 390,
            atLargestSize: false,
        )
    }
}

#endif
