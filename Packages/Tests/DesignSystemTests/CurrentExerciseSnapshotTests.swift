// Runs only where UIKit exists, so `swift test` on macOS compiles it away and stays fast.
#if canImport(UIKit) && !os(watchOS)

import DesignSystem
import SwiftUI
import Testing

/// The current exercise of a workout on the rail, as the workout screen composes it: its node
/// large and green, its name grown, which set it is on with its bars, its plan's numbers
/// large, the label as tall as they are, the next row under it. At AX5 the numbers' unit
/// goes under them, and nothing truncates.
@Suite("Current exercise")
struct CurrentExerciseSnapshotTests {
    private static let width: CGFloat = 390

    private struct Row: Identifiable {
        let id = UUID()
        let title: String
        let detail: [String]
        var focus: RowFocus?
        var bars: SetProgress?
    }

    private func rail(_ rows: [Row]) -> some View {
        Rail(rows, current: rows.first?.id) { row in
            RowLabel(
                title: row.title,
                detail: row.detail,
                focus: row.focus,
                bars: row.bars,
            )
            .railRow()
        } end: {
            FloatingButtonRoom()
        }
        .padding(Spacing.md)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color.pp(.background))
    }

    private let next = Row(title: "Push-up", detail: ["3 × 10 reps"])

    /// Three sets at 10 × 25, the first logged at 8: labeled under their bars, the first in purple.
    private static let labeled: [SetMark] = [
        SetMark(full: "8×25", short: "8", state: .logged, opens: true),
        SetMark(full: "10×25", short: "10", state: .current, opens: true),
        SetMark(full: "10×25", short: "10", state: .toCome, opens: false),
    ]

    /// The bench on its second set of three, labeled, then rest 2:00, with `note` under it.
    private func bench(note: String? = nil) -> Row {
        var focus = RowFocus(
            place: SetPlace(word: "Set", number: 2, total: 3),
            figures: [
                .init(number: "10", unit: "reps", opens: true),
                .init(number: "25", unit: "lb/side", opens: true),
            ],
            spokenFigures: "10 reps, 25 pounds per side",
        )
        focus.after = .init(label: "next", "rest 2:00")
        focus.sets = Self.labeled
        focus.note = note
        return Row(
            title: "Dumbbell bench press",
            detail: ["3 × 10 reps", "25 lb/side"],
            focus: focus,
            bars: SetProgress(done: 1, total: 3, spoken: "1 of 3 sets done"),
        )
    }

    private static let shortNote = "Seat on 4"
    private static let longNote =
        "Seat on 4, elbows tucked, pause two seconds at the bottom; left knee goes lighter"

    @Test("Each set labeled, the figures with chevrons, then rest under them")
    func labeledSets() {
        assertThemedSnapshots(of: rail([bench(), next]), width: Self.width)
    }

    @Test("Long figures, 120 reps and 102.5 lb/side, show whole, at AX5 one over the other")
    func longFigures() {
        var row = bench()
        row.focus?.figures = [
            .init(number: "120", unit: "reps", opens: true),
            .init(number: "102.5", unit: "lb/side", opens: true),
        ]
        assertThemedSnapshots(of: rail([row, next]), width: Self.width)
    }

    @Test("A short note sits under the name, above the set line")
    func shortNote() {
        assertThemedSnapshots(
            of: rail([bench(note: Self.shortNote), next]),
            width: Self.width,
            includingLight: true,
        )
    }

    /// At AX5 nothing truncates and nothing overlaps.
    @Test("A long note shows whole, on as many lines as it takes")
    func longNote() {
        assertThemedSnapshots(
            of: rail([bench(note: Self.longNote), next]),
            width: Self.width,
            includingLight: true,
        )
    }

    @Test("One side at a time: the side under its pair, the set before at both sides' reps")
    func oneSide() {
        var focus = RowFocus(
            place: SetPlace(word: "Set", number: 2, total: 3),
            side: "Right",
            figures: [
                .init(number: "10", unit: "reps", opens: true),
                .init(number: "30", unit: "lb", opens: true),
            ],
            spokenFigures: "10 reps, 30 pounds",
        )
        focus.after = .init(label: "next", "rest 2:00")
        focus.sets = [
            SetMark(full: "10/8×30", short: "10/8", state: .logged, opens: true),
            SetMark(full: "Right", short: "R", state: .current, opens: true, isSide: true),
            SetMark(full: "10×30", short: "10", state: .toCome, opens: false),
        ]
        let current = Row(
            title: "Dumbbell row",
            detail: ["3 × 10 reps per side", "30 lb"],
            focus: focus,
            bars: SetProgress(done: 1, total: 3, sidesDone: 1, spoken: "1 of 3 sets done"),
        )
        assertThemedSnapshots(of: rail([current, next]), width: Self.width)
    }

    @Test("A long note on an exercise done a side at a time, above its caption line")
    func oneSideLongNote() {
        var focus = RowFocus(
            place: SetPlace(word: "Set", number: 1, total: 3),
            side: "Right",
            figures: [
                .init(number: "10", unit: "reps"),
                .init(number: "30", unit: "lb"),
            ],
            spokenFigures: "10 reps, 30 pounds",
        )
        focus.note = Self.longNote
        let current = Row(
            title: "Dumbbell row",
            detail: ["3 × 10 reps per side", "30 lb"],
            focus: focus,
            bars: SetProgress(done: 0, total: 3, sidesDone: 1, spoken: "0 of 3 sets done"),
        )
        assertThemedSnapshots(of: rail([current, next]), width: Self.width)
    }

    @Test("Bodyweight: a time per side")
    func bodyweight() {
        let current = Row(
            title: "Kneeling hip flexor stretch",
            detail: ["1m per side"],
            focus: RowFocus(
                place: SetPlace(word: "Set", number: 1, total: 1),
                figures: [.init(number: "1m", unit: "per side")],
                spokenFigures: "60 seconds per side",
            ),
        )
        assertThemedSnapshots(of: rail([current, next]), width: Self.width)
    }
}

#endif
