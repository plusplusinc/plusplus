// Runs only where UIKit exists, so `swift test` on macOS compiles it away and stays fast.
#if canImport(UIKit) && !os(watchOS)

import SwiftUI
import Testing
@testable import DesignSystem

/// A progression's card as Swap exercise shows it, from plain values, and what stands for one
/// around an exercise in none.
@MainActor
@Suite("Progression cards, drawn")
struct ProgressionCardSnapshotTests {
    private static let longName =
        "Half-kneeling single-arm landmine press with a slow three-second lowering"

    @Test("Names at the card's inset, one long and checked, over Add exercise and the pill")
    func card() {
        let page = VStack(spacing: Spacing.sm + Spacing.xs) {
            RowCard(
                "Pressing overhead without waking the baby",
                menuID: "more",
                hasRows: true,
                addTitle: "Add exercise",
                addID: "add",
                add: { },
                menu: { },
                middle: { },
                rows: {
                    ProgressionRow(
                        "Push-up",
                        equipment: nil,
                        isChecked: false,
                        isLast: false,
                    )
                    ProgressionRow(
                        Self.longName,
                        equipment: "Barbell, landmine",
                        isChecked: true,
                        isLast: true,
                    )
                },
            )
            AddPill("Add to another progression") { }
        }
        assertThemedSnapshots(of: page.onSnapshotScreen(), width: 390, includingLight: true)
    }

    @Test("In none, the exercise's row alone in a card, no line under it, and its pill")
    func alone() {
        let page = VStack(spacing: Spacing.lg) {
            Card {
                ProgressionRow(
                    "Dumbbell bench press",
                    equipment: "Bench, dumbbells",
                    isChecked: true,
                    isLast: true,
                )
            }
            AddPill("Add to progression") { }
        }
        assertThemedSnapshots(of: page.onSnapshotScreen(), width: 390, atLargestSize: false)
    }
}

#endif
