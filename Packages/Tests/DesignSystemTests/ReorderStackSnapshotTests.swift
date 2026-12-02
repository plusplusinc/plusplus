// Runs only where UIKit exists, so `swift test` on macOS compiles it away and stays fast.
#if canImport(UIKit) && !os(watchOS)

import SwiftUI
import Testing
@testable import DesignSystem

/// Routine's rows in a `ReorderStack`, from plain values: at rest, one with more exercises than
/// two lines hold, which ends "+N", the one up, its line led green, one short, and one waiting,
/// led gray, on Routine's card; the last held over the second's place, its card raised as a
/// rail's is; and the second waiting to enter, its place shut. The
/// hold, the finger, and the haptics are the phone's; where the gap opens is `RailDragTests`'.
@Suite("Reorder stack, drawn")
struct ReorderStackSnapshotTests {
    private struct Item: Identifiable {
        let id: Int
        let title: String
        var next: WorkoutRow.Next?
        let length: String
        let exercises: [String]
    }

    private static let items = [
        Item(id: 1, title: "Push", length: "45 min", exercises: [
            "Bench press", "Overhead press", "Incline dumbbell press", "Lateral raise",
            "Triceps pushdown", "Push-up",
        ]),
        Item(id: 2, title: "Pull", next: .up("Up next"), length: "40 min", exercises: [
            "Pull-up", "Barbell row", "Face pull", "Biceps curl",
        ]),
        Item(id: 3, title: "Legs", length: "50 min", exercises: ["Back squat"]),
        Item(
            id: 4,
            title: "Core",
            next: .coming("Up Thursday"),
            length: "15 min",
            exercises: ["Plank"],
        ),
    ]

    private func stack(
        drag: RailDragState<Int>? = nil,
        offset: CGFloat = 0,
        arriving: Int? = nil,
    ) -> some View {
        Card("Workouts") {
            ReorderStack(Self.items, drag: drag, cardOffset: offset, arriving: arriving) { item in
                OrderRow(
                    place: item.id,
                    title: item.title,
                    next: item.next,
                    shape: WorkoutRow.Shape(
                        length: item.length,
                        kind: "Strength",
                        equipment: Array(item.exercises.prefix(2)),
                        segments: [("Chest", 0.6), ("Back", 0.4)],
                        fill: 0.8,
                    ),
                )
            }
        }
        .padding(Spacing.md)
        .background(Color.pp(.background))
    }

    @Test("Rows long, up, short, and waiting, at rest")
    func atRest() {
        assertThemedSnapshots(of: stack(), width: 390)
    }

    @Test("The last row held over the second's place, raised on its card")
    func held() {
        let drag = RailDragState(lifted: 4, origin: .end, slot: .before(2), grab: 20)
        assertThemedSnapshots(of: stack(drag: drag, offset: 12), width: 390)
    }

    @Test("A row waiting to enter takes no room and draws nothing")
    func arriving() {
        assertThemedSnapshots(of: stack(arriving: 2), width: 390)
    }
}

#endif
