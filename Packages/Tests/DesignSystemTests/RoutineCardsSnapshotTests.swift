// Runs only where UIKit exists, so `swift test` on macOS compiles it away and stays fast.
#if canImport(UIKit) && !os(watchOS)

import SwiftUI
import Testing
@testable import DesignSystem

/// Routine's last two cards and the schedule's wheel under them, from plain values, with names
/// as long as the maintainer's: the workouts' rows on a card with no caption, Loop and Shuffle,
/// each saying what it does, and the wheel at rest, its middle row at full strength and the
/// rows away from it smaller and fainter. On Void's black the cards rise a step instead of
/// sinking.
@Suite("Routine's cards, drawn")
struct RoutineCardsSnapshotTests {
    private static let old = "Don\u{2019}t feel like an old man yet"
    private static let kids = "Throwing my kids up in the air"
    private static let foundation = "Foundation builder"

    private static let rows: [ScheduleWheel.Row] = {
        let days = [
            ("Tue 1", "Tuesday, December 1"),
            ("Thu 3", "Thursday, December 3"),
            ("Fri 4", "Friday, December 4"),
            ("Sat 5", "Saturday, December 5"),
            ("Mon 7", "Monday, December 7"),
            ("Tue 8", "Tuesday, December 8"),
            ("Thu 10", "Thursday, December 10"),
        ]
        let names = [kids, foundation, old]
        return days.indices.map { index in
            .init(
                date: days[index].0,
                spokenDate: days[index].1,
                workout: names[index % names.count],
                isToday: index == 0,
            )
        }
    }()

    private func page(shuffles: Bool = false, resting: Int = 0) -> some View {
        VStack(spacing: Spacing.md) {
            Card("Workouts") {
                // Its three stretches left off the line and counted in its "+N".
                OrderRow(
                    place: 1,
                    title: Self.old,
                    lead: "Up today",
                    isUp: true,
                    length: "35 min",
                    exercises: [
                        "Forward arm circles", "Backward arm circles", "Inchworm",
                        "Goblet squat", "Push-up", "Dumbbell row", "Plank",
                    ],
                    named: ["Goblet squat", "Push-up", "Dumbbell row", "Plank"],
                )
                OrderRow(
                    place: 2,
                    title: Self.kids,
                    length: "25 min",
                    exercises: ["Forward arm circles", "Backward arm circles", "Inchworm"],
                )
            }
            Card("Order") {
                OptionRow("Loop", detail: "Repeats the workouts in order", isChosen: !shuffles) { }
                OptionRow(
                    "Shuffle",
                    detail: "Picks the next workout automatically",
                    isChosen: shuffles,
                    isLast: true,
                ) { }
            }
            ScheduleWheel(Self.rows, resting: resting, isStill: true)
        }
        .padding(Spacing.md)
        .background(Color.pp(.background))
    }

    @Test("The wheel rests on today, green, with nothing before it")
    func atRest() {
        assertThemedSnapshots(of: page(), width: 390)
    }

    @Test("Further on, the rows either side of the middle shrink and fade")
    func further() {
        assertThemedSnapshots(
            of: page(shuffles: true, resting: 3),
            width: 390,
            atLargestSize: false,
        )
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
