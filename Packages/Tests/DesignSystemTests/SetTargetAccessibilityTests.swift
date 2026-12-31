// Runs only where UIKit exists, so `swift test` on macOS compiles it away and stays fast.
#if canImport(UIKit) && !os(watchOS)

import SwiftUI
import Testing
import UIKit
@testable import DesignSystem

/// What VoiceOver reaches on the current exercise's line: after the row's own element, which
/// keeps its label, each set that opens is a button of its own, then each large figure; a set to
/// come is none. At the accessibility sizes the line is gone, and each logged set is a button in
/// the list under the figures.
@MainActor
@Suite("Set targets' accessibility")
struct SetTargetAccessibilityTests {
    private static func mark(_ round: Int, _ reps: Int, _ state: SetMark.State) -> SetMark {
        let word = switch state {
        case .logged: "logged"
        case .current: "current"
        case .toCome: "to come"
        }
        return SetMark(
            full: "\(reps)×35",
            short: "\(reps)",
            state: state,
            opens: state != .toCome,
            spoken: "Set \(round), \(word), \(reps) reps, 35 pounds",
        )
    }

    private static let focus: RowFocus = {
        var focus = RowFocus(
            place: SetPlace(word: "Set", number: 2, total: 3),
            figures: [
                .init(number: "10", unit: "reps", opens: true, spoken: "10 reps"),
                .init(number: "35", unit: "lb", opens: true, spoken: "35 pounds"),
            ],
            spokenFigures: "10 reps, 35 pounds",
        )
        focus.sets = [mark(1, 8, .logged), mark(2, 10, .current), mark(3, 10, .toCome)]
        return focus
    }()

    private func exercise(
        _ type: DynamicTypeSize = .large,
        focus: RowFocus = Self.focus,
    ) -> some View {
        RowLabel(
            title: "Goblet squat",
            detail: ["3 × 10 reps", "35 lb"],
            focus: focus,
            bars: SetProgress(done: 1, total: 3, spoken: "1 of 3 sets done"),
        )
        .accessibilityAddTraits(.isButton)
        .setTargets()
        .accessibilityElement(children: .contain)
        .environment(\.openSet, SetOpener(row: UUID()) { _ in })
        .environment(\.dynamicTypeSize, type)
        .frame(width: 402)
    }

    /// The buttons in the tree, in order, by label. The row's ignored parts are in the tree as
    /// automation reads it, but are no buttons.
    private func buttons(_ view: some View) throws -> [String] {
        try AccessibilityTree.nodes(of: view)
            .filter {
                $0.isAccessibilityElement && !$0.accessibilityElementsHidden
                    && $0.accessibilityTraits.contains(.button)
            }
            .map { $0.accessibilityLabel ?? "" }
    }

    @Test("The row, then each set that opens as a button, then each figure; no set to come")
    func buttons() throws {
        let read = try buttons(exercise())
        #expect(read.first?.hasPrefix("Goblet squat, Set 2 of 3") == true, "\(read)")
        #expect(Array(read.dropFirst()) == [
            "Set 1, logged, 8 reps, 35 pounds",
            "Set 2, current, 10 reps, 35 pounds",
            "10 reps",
            "35 pounds",
        ])
    }

    @Test("The note is its own button after the row, read with its words, the sets' after it")
    func note() throws {
        var focus = Self.focus
        focus.note = "Seat on 4"
        let read = try buttons(exercise(focus: focus))
        #expect(read.first?.hasPrefix("Goblet squat, Set 2 of 3") == true, "\(read)")
        #expect(Array(read.dropFirst()) == [
            "Cues, Seat on 4",
            "Set 1, logged, 8 reps, 35 pounds",
            "Set 2, current, 10 reps, 35 pounds",
            "10 reps",
            "35 pounds",
        ])
    }

    @Test("At the largest size, each figure, then each logged set listed under them, a button")
    func largest() throws {
        let read = try buttons(exercise(.accessibility5))
        #expect(Array(read.dropFirst()) == [
            "10 reps",
            "35 pounds",
            "Set 1, logged, 8 reps, 35 pounds",
        ], "\(read)")
    }
}

#endif
