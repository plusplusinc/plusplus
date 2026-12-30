// Runs only where UIKit exists, so `swift test` on macOS compiles it away and stays fast.
#if canImport(UIKit) && !os(watchOS)

import SwiftUI
import Testing
@testable import DesignSystem

/// Void as it is drawn: a workout mid-set on the black screen, and a sheet's rows on the
/// sheet's lifted gray. What its colors keep (their ratios, a sheet's step) is
/// `VoidTests`'; these hold how they land on screen. Colors only: the layouts at the
/// largest text size are the rail's, the current exercise's, and the value row's own snapshots',
/// so these skip it.
@Suite("Void snapshots")
struct VoidSnapshotTests {
    private static let width: CGFloat = 390

    private typealias Row = SnapshotRow

    /// A finished exercise, the current one on its second set of three, and one to come: every
    /// rail color, the set bars, and the current exercise's figures.
    @Test("A workout mid-set on the black screen")
    func midSet() {
        let finished = Row(title: "Push-up", detail: ["3 × 10 reps"])
        let current = Row(
            title: "Dumbbell bench press",
            detail: ["3 × 10 reps", "25 lb/side"],
            focus: RowFocus(
                place: SetPlace(word: "Set", number: 2, total: 3),
                figures: [.init(number: "10", unit: "reps"), .init(number: "25", unit: "lb/side")],
                spokenFigures: "10 reps, 25 pounds a side",
            ),
            bars: SetProgress(done: 1, total: 3, spoken: "1 of 3 sets done"),
        )
        let rows = [finished, current, Row(title: "Incline push-up", detail: ["3 × 10 reps"])]
        let view = snapshotRail(rows, done: [finished.id], current: current.id)
            .environment(\.isVoid, true)
        assertThemedSnapshots(of: view, width: Self.width, atLargestSize: false)
    }

    /// The exercise sheet's rows, one open, on the sheet's gray: the rows a step above it, the
    /// keys and the quieter text on them.
    @Test("A sheet's rows on the sheet's lifted gray")
    func sheetRows() {
        let view = VStack(spacing: Spacing.sm) {
            ValueRow(
                label: "Sets",
                value: "3",
                spokenValue: "3",
                isOpen: false,
                canDecrease: true,
                canIncrease: true,
                onToggle: { },
                onStep: { _ in },
            )
            ValueRow(
                label: "Reps",
                note: "Per set",
                value: "10",
                spokenValue: "10",
                isOpen: true,
                canDecrease: true,
                canIncrease: true,
                onToggle: { },
                onStep: { _ in },
            )
        }
        .padding(Spacing.md)
        .background(Color.pp(.background))
        .environment(\.isOnSheet, true)
        .environment(\.isVoid, true)
        assertThemedSnapshots(of: view, width: Self.width, atLargestSize: false)
    }
}

#endif
