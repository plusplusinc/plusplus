// Runs only where UIKit exists, so `swift test` on macOS compiles it away and stays fast.
#if canImport(UIKit) && !os(watchOS)

import SwiftUI
import Testing
@testable import DesignSystem

/// What changes with a system display setting on, in one specimen: a workout mid-set (a finished
/// exercise, the current one on its second set of three, and one with a set done), a Balance row,
/// a choice, and the drawer's place. Every other snapshot holds how each looks with the settings
/// off. Colors and marks only, so none at the largest text size.
@Suite("Accessibility settings")
struct AccessibilitySettingsSnapshotTests {
    private struct Row: Identifiable {
        let id: Int
        let title: String
        var focus: RowFocus?
        var bars: SetProgress?
    }

    private var focus: RowFocus {
        var focus = RowFocus(
            place: SetPlace(word: "Set", number: 2, total: 3),
            figures: [.init(number: "10", unit: "reps")],
            spokenFigures: "10 reps",
        )
        focus.sets = [
            SetMark(full: "10×25", short: "10", state: .logged, opens: true),
            SetMark(full: "10×25", short: "10", state: .current, opens: true),
            SetMark(full: "10×25", short: "10", state: .toCome, opens: false),
        ]
        return focus
    }

    private var specimen: some View {
        let rows = [
            Row(id: 0, title: "Push-up"),
            Row(
                id: 1,
                title: "Bench press",
                focus: focus,
                bars: SetProgress(done: 1, total: 3, spoken: ""),
            ),
            Row(id: 2, title: "Pull-up", bars: SetProgress(done: 1, total: 3, spoken: "")),
        ]
        return VStack(alignment: .leading, spacing: Spacing.lg) {
            Rail(rows, links: [], current: 1, done: [0]) { row in
                RowLabel(
                    title: row.title,
                    detail: ["3 × 10 reps"],
                    focus: row.focus,
                    bars: row.bars,
                )
                .railRow()
            } end: {
                EmptyView()
            }
            CountRow("Arms", count: "4", fraction: 0.4, isStressed: true, spoken: "Arms")
            SegmentedChoice(
                label: "Reps",
                choices: [(false, "Constant"), (true, "Variable")],
                selection: .constant(true),
            )
            Button("Routine", systemImage: "calendar") { }
                .buttonStyle(DrawerButtonStyle(isSelected: true))
        }
        .padding(Spacing.md)
        .background(Color.pp(.background))
    }

    @Test("Increase Contrast: the quieter words, purple, and a choice's picked part stand out")
    func increaseContrast() {
        assertThemedSnapshots(
            of: specimen.environment(\._colorSchemeContrast, .increased),
            width: 390,
            includingLight: true,
            atLargestSize: false,
        )
    }

    @Test("Differentiate Without Color: done is checked or solid, to do is an outline")
    func differentiateWithoutColor() {
        assertThemedSnapshots(
            of: specimen.environment(\._accessibilityDifferentiateWithoutColor, true),
            width: 390,
            atLargestSize: false,
        )
    }
}

#endif
