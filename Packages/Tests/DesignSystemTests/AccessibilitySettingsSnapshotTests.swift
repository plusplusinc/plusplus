// Runs only where UIKit exists, so `swift test` on macOS compiles it away and stays fast.
#if canImport(UIKit) && !os(watchOS)

import SwiftUI
import Testing
@testable import DesignSystem

/// What changes with a system display setting on, in one specimen: a workout mid-set (a finished
/// exercise, the current one on its second set of three, and one with a set done), a choice, and
/// the drawer's place. Every other snapshot holds how each looks with the settings
/// off. Colors and marks only, so none at the largest text size.
@Suite("Accessibility settings")
struct AccessibilitySettingsSnapshotTests {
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
        let detail = ["3 × 10 reps"]
        let bars = SetProgress(done: 1, total: 3, spoken: "")
        let rows = [
            SnapshotRow(title: "Push-up", detail: detail),
            SnapshotRow(title: "Bench press", detail: detail, focus: focus, bars: bars),
            SnapshotRow(title: "Pull-up", detail: detail, bars: bars),
        ]
        return VStack(alignment: .leading, spacing: Spacing.lg) {
            Rail(rows, links: [], current: rows[1].id, done: [rows[0].id]) { row in
                RowLabel(row).railRow()
            } end: {
                EmptyView()
            }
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
