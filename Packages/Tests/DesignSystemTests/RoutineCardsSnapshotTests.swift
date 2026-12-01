// Runs only where UIKit exists, so `swift test` on macOS compiles it away and stays fast.
#if canImport(UIKit) && !os(watchOS)

import SwiftUI
import Testing
@testable import DesignSystem

/// Routine's last two cards, from plain values: the workouts' rows on a card with no caption,
/// and Loop and Shuffle, the chosen one previewing what comes next, "Pull today" green, the
/// other its one line. On Void's black the cards rise a step instead of sinking.
@Suite("Routine's cards, drawn")
struct RoutineCardsSnapshotTests {
    private static let preview = QueuePreview([
        .init(workout: "Pull", day: "today"),
        .init(workout: "Legs", day: "Thursday"),
        .init(workout: "Push", day: "Friday"),
        .init(workout: "Pull", day: "Saturday"),
    ], isUp: true)

    private static let loopLine = "In this order, around again"
    private static let shuffleLine = "A new order each time around"

    private func page(preview: QueuePreview? = Self.preview, shuffles: Bool = false) -> some View {
        VStack(spacing: Spacing.md) {
            Card("Workouts") {
                OrderRow(
                    place: 1,
                    title: "Push",
                    length: "45 min",
                    exercises: ["Bench press", "Overhead press", "Incline dumbbell press"],
                )
                OrderRow(
                    place: 2,
                    title: "Pull",
                    lead: "Up today",
                    isUp: true,
                    length: "40 min",
                    exercises: ["Pull-up", "Barbell row"],
                )
            }
            Card("Order") {
                option(
                    "Loop",
                    line: Self.loopLine,
                    preview: preview,
                    isChosen: !shuffles,
                    isLast: false,
                )
                option(
                    "Shuffle",
                    line: Self.shuffleLine,
                    preview: preview,
                    isChosen: shuffles,
                    isLast: true,
                )
            }
        }
        .padding(Spacing.md)
        .background(Color.pp(.background))
    }

    private func option(
        _ title: String,
        line: String,
        preview: QueuePreview?,
        isChosen: Bool,
        isLast: Bool,
    ) -> some View {
        let shown = isChosen ? preview : nil
        return OptionRow(
            title,
            details: shown?.candidates ?? [Text(line)],
            isChosen: isChosen,
            isLast: isLast,
        ) { }
    }

    @Test("Loop chosen previews what comes next; Shuffle reads its line")
    func loopChosen() {
        assertThemedSnapshots(of: page(), width: 390)
    }

    @Test("Shuffle chosen previews what comes next; Loop reads its line, both rows as tall")
    func shuffleChosen() {
        assertThemedSnapshots(of: page(shuffles: true), width: 390, atLargestSize: false)
    }

    @Test("With nothing to preview, the chosen option reads its line too")
    func nothingToPreview() {
        assertThemedSnapshots(of: page(preview: nil), width: 390, atLargestSize: false)
    }

    @Test("On Void, the cards rise a step off the black")
    func void() {
        assertThemedSnapshots(
            of: page().environment(\.isVoid, true),
            width: 390,
            atLargestSize: false,
        )
    }

    @Test("Where four don't fit two lines, the preview drops entries from the end")
    func narrow() {
        assertThemedSnapshots(
            of: Card("Order") {
                option(
                    "Loop",
                    line: Self.loopLine,
                    preview: Self.preview,
                    isChosen: true,
                    isLast: true,
                )
            }
            .padding(Spacing.md)
            .background(Color.pp(.background)),
            width: 260,
            atLargestSize: false,
        )
    }
}

#endif
