// Runs only where UIKit exists, so `swift test` on macOS compiles it away and stays fast.
#if canImport(UIKit) && !os(watchOS)

import SwiftUI
import Testing
@testable import DesignSystem

/// Routine's last two cards, from plain values, with names as long as the maintainer's: the
/// workouts' rows on a card with no caption, and Loop and Shuffle, each saying what it does and
/// showing its week, a line a day, today's weekday green. On Void's black
/// the cards rise a step instead of sinking.
@Suite("Routine's cards, drawn")
struct RoutineCardsSnapshotTests {
    private static let old = "Don\u{2019}t feel like an old man yet"
    private static let kids = "Throwing my kids up in the air"
    private static let foundation = "Foundation builder"

    private static func week(_ names: [String]) -> WeekPreview {
        let days = [
            ("Tue", "Tuesday"),
            ("Wed", "Wednesday"),
            ("Thu", "Thursday"),
            ("Fri", "Friday"),
            ("Mon", "Monday"),
        ]
        return WeekPreview(zip(days, names).enumerated().map { index, pair in
            .init(
                weekday: pair.0.0,
                spokenWeekday: pair.0.1,
                workout: pair.1,
                isToday: index == 0,
            )
        })
    }

    private static let loop = week([old, kids, foundation, old, kids])
    private static let shuffle = week([old, foundation, kids, foundation, old])

    private func page(previews: Bool = true, shuffles: Bool = false) -> some View {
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
            order(previews: previews, shuffles: shuffles)
        }
        .padding(Spacing.md)
        .background(Color.pp(.background))
    }

    private func order(previews: Bool, shuffles: Bool) -> some View {
        Card("Order") {
            OptionRow(
                "Loop",
                detail: "Repeats the workouts in order",
                preview: previews ? Self.loop : nil,
                isChosen: !shuffles,
            ) { }
            OptionRow(
                "Shuffle",
                detail: "Picks the next workout automatically",
                preview: previews ? Self.shuffle : nil,
                isChosen: shuffles,
                isLast: true,
            ) { }
        }
    }

    @Test("Both options show their week at full strength, only the mark saying which is chosen")
    func loopChosen() {
        assertThemedSnapshots(of: page(), width: 390)
    }

    @Test("Shuffle chosen moves only the mark")
    func shuffleChosen() {
        assertThemedSnapshots(of: page(shuffles: true), width: 390, atLargestSize: false)
    }

    @Test("With nothing to preview, each option shows its name and line alone")
    func nothingToPreview() {
        assertThemedSnapshots(of: page(previews: false), width: 390, atLargestSize: false)
    }

    @Test("On Void, the cards rise a step off the black")
    func void() {
        assertThemedSnapshots(
            of: page().environment(\.isVoid, true),
            width: 390,
            atLargestSize: false,
        )
    }

    @Test("Where a name can't fit, it is cut at its tail, and the weekdays keep their column")
    func narrow() {
        assertThemedSnapshots(
            of: order(previews: true, shuffles: false)
                .padding(Spacing.md)
                .background(Color.pp(.background)),
            width: 300,
            atLargestSize: false,
        )
    }
}

#endif
