// Runs only where UIKit exists, so `swift test` on macOS compiles it away and stays fast.
#if canImport(UIKit) && !os(watchOS)

import SwiftUI
import Testing
@testable import DesignSystem

/// Routine's Workouts card, from plain values, with names as long as the maintainer's: each
/// name kept to one line, the one up "Today" in green, the next "Thursday" in gray, with their
/// grips; with Shuffle on, the grips gone and the rows across the card's width; and on Void's
/// black, the card a step above it rather than sunk.
@Suite("Routine's cards, drawn")
struct RoutineCardsSnapshotTests {
    private func card(isMovable: Bool = true) -> some View {
        Card("Workouts") {
            OrderRow(
                place: 1,
                title: "Don\u{2019}t feel like an old man yet, part two",
                isMovable: isMovable,
                next: .up("Today"),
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
                title: "Throwing my kids up in the air",
                isMovable: isMovable,
                next: .coming("Thursday"),
                shape: WorkoutRow.Shape(
                    length: "25 min",
                    kind: "Strength",
                    equipment: ["Dumbbells"],
                    segments: [("Shoulders", 0.6), ("Legs", 0.4)],
                    fill: 0.72,
                ),
            )
        }
        .padding(Spacing.md)
        .background(Color.pp(.background))
    }

    @Test("Long names on one line, Today in green and Thursday in gray, each under its row")
    func workouts() {
        assertThemedSnapshots(of: card(), width: 390)
    }

    @Test("With Shuffle on, no grips, and the rows across the card")
    func shuffleOn() {
        assertThemedSnapshots(of: card(isMovable: false), width: 390, atLargestSize: false)
    }

    /// Rows scrolled to the middle of a list taller than its room: content goes on both ways.
    @Test("Rows past both edges of their scroll view, a soft shadow at each, light and dark")
    func edgeShades() {
        let list = ScrollView {
            VStack(spacing: 0) {
                ForEach(1 ..< 9) { place in
                    OrderRow(place: place, title: "Workout \(place)", next: .coming("Thursday"))
                        .padding(.horizontal, Spacing.md)
                }
            }
        }
        .defaultScrollAnchor(.center)
        .frame(height: 220)
        // A snapshot draws a scroll view's content unclipped; on screen it clips.
        .clipped()
        .scrollEdgeShades(topRadius: Radius.card)
        .background(Color.pp(.well), in: .rect(cornerRadius: Radius.card, style: .continuous))
        .padding(Spacing.md)
        .background(Color.pp(.background))
        assertThemedSnapshots(of: list, width: 390, includingLight: true, atLargestSize: false)
    }

    @Test("On Void, the card rises a step off the black")
    func void() {
        assertThemedSnapshots(
            of: card().environment(\.isVoid, true),
            width: 390,
            atLargestSize: false,
        )
    }
}

#endif
