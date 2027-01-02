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
                    ProgressionRow("Push-up", equipment: nil, isChecked: false)
                    ProgressionRow(Self.longName, equipment: "Barbell, landmine", isChecked: true)
                        .environment(\.isLastRow, true)
                },
            )
            AddPill("Add to another progression") { }
        }
        assertThemedSnapshots(of: page.onSnapshotScreen(), width: 390, includingLight: true)
    }

    @Test("In Customize, each row's grip at its end, past the check, clear of a long name")
    func movable() {
        let page = RowCard(
            "Push-ups",
            menuID: "more",
            hasRows: true,
            addTitle: "Add exercise",
            addID: "add",
            add: { },
            menu: { },
            middle: { },
            rows: {
                ProgressionRow("Push-up", equipment: nil, isChecked: false, hasGrip: true)
                ProgressionRow(
                    Self.longName,
                    equipment: "Barbell, landmine",
                    isChecked: true,
                    hasGrip: true,
                )
                .environment(\.isLastRow, true)
            },
        )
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
                )
                .environment(\.isLastRow, true)
            }
            AddPill("Add to progression") { }
        }
        assertThemedSnapshots(of: page.onSnapshotScreen(), width: 390, atLargestSize: false)
    }
}

#endif
