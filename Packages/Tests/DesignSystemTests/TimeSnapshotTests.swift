// Runs only where UIKit exists, so `swift test` on macOS compiles it away and stays fast.
#if canImport(UIKit) && !os(watchOS)

import SwiftUI
import Testing
import UIKit
@testable import DesignSystem

/// When workouts start, from plain values: Routine's Time row, the cards of its sheet, and a
/// workout's row with the time after its day; and what VoiceOver reads of them.
@MainActor
@Suite("Workout times, drawn")
struct TimeSnapshotTests {
    private static let width: CGFloat = 390
    private static let differing: [TimeRow.Day] = [
        .init(name: "Tue", spokenName: "Tuesday", time: "7:00\u{A0}AM"),
        .init(name: "Sat", spokenName: "Saturday", time: "9:00\u{A0}AM"),
    ]

    private var rows: some View {
        VStack(spacing: Spacing.md) {
            TimeRow(time: nil) { }
            TimeRow(time: "6:00\u{A0}PM") { }
            // The same height whether or not a day differs.
            TimeRow(time: "6:00\u{A0}PM", isByDay: true) { }
            TimeRow(time: "6:00\u{A0}PM", differing: Self.differing, isByDay: true) { }
        }
        .padding(Spacing.md)
        .background(Color.pp(.background))
    }

    private enum Choice {
        case none
        case constant
        case variable
    }

    private func times(
        _ choice: Choice,
        onStep: @escaping (Int, StepKey) -> Void = { _, _ in },
    ) -> some View {
        let days = [("Mon", "Monday", 1080.0), ("Tue", "Tuesday", 420), ("Thu", "Thursday", 1080)]
        return TimesCard(
            choices: [(.none, "None"), (.constant, "Constant"), (.variable, "Variable")],
            selection: .constant(choice),
            isOpen: choice != .none,
            isByDay: choice == .variable,
            lines: days.enumerated().map { index, day in
                let time = choice == .variable ? day.2 : 1080
                let text = time == 420 ? "7:00\u{A0}AM" : "6:00\u{A0}PM"
                return SetSteps.Line(
                    id: index + 1,
                    name: day.0,
                    spokenName: day.1,
                    value: text,
                    number: time,
                    spokenValue: text,
                    canDecrease: true,
                    canIncrease: true,
                    ruler: ValueRuler(
                        value: time,
                        range: 0 ... 1435,
                        tick: 5,
                        medium: 30,
                        major: 60,
                        spacing: 7,
                        label: { "\(Int($0) / 60)" },
                        onChange: { _ in },
                    ),
                )
            },
            onStep: onStep,
        )
    }

    private func reminder(_ lead: Int, isRefused: Bool = false) -> some View {
        ReminderCard(
            choices: [(0, "Off"), (5, "5 min before"), (10, "10 min before")],
            selection: .constant(lead),
            isRefused: isRefused,
        ) { }
    }

    private func onSheet(_ content: some View) -> some View {
        content.padding(Spacing.md).sheetGround()
    }

    @Test("No time, one, one by day, and one with the days that differ under it")
    func row() {
        assertThemedSnapshots(of: rows, width: Self.width, includingLight: true)
    }

    @Test("On Void, the row's card rises a step off the black")
    func void() {
        assertThemedSnapshots(
            of: rows.environment(\.isVoid, true),
            width: Self.width,
            atLargestSize: false,
        )
    }

    @Test("No time: the choice alone")
    func none() {
        assertThemedSnapshots(of: onSheet(times(.none)), width: Self.width)
    }

    @Test("One time: its keys and ruler")
    func constant() {
        assertThemedSnapshots(
            of: onSheet(times(.constant)),
            width: Self.width,
            includingLight: true,
        )
    }

    @Test("Each day's time, the ruler under the first")
    func variable() {
        assertThemedSnapshots(
            of: onSheet(times(.variable)),
            width: Self.width,
            includingLight: true,
        )
    }

    @Test("A reminder off, ten minutes before, and with notifications refused")
    func reminders() {
        let cards = VStack(spacing: Spacing.sm) {
            reminder(0)
            reminder(10)
            reminder(10, isRefused: true)
        }
        assertThemedSnapshots(of: onSheet(cards), width: Self.width, includingLight: true)
    }

    @Test("A workout's day with its time after it")
    func nextWithTime() {
        let rows = VStack(spacing: 0) {
            WorkoutRow("Push", next: .up("Today", at: "6:00\u{A0}PM"))
            WorkoutRow("Pull", next: .coming("Wednesday, Dec 16", at: "7:00\u{A0}AM"))
        }
        .padding(Spacing.md)
        .background(Color.pp(.background))
        assertThemedSnapshots(of: rows, width: Self.width)
    }

    @Test("VoiceOver reads the row as one button, the days by their full names")
    func rowSpoken() throws {
        let row = TimeRow(time: "6:00 PM", differing: Self.differing, isByDay: true) { }
        let node = try #require(
            AccessibilityTree.nodes(of: row.frame(width: Self.width))
                .first { $0.accessibilityLabel == "Time" },
        )
        #expect(node.accessibilityTraits.contains(.button))
        #expect(node.accessibilityValue?.replacing("\u{A0}", with: " ")
            == "6:00 PM, Tuesday 7:00 AM, Saturday 9:00 AM")
    }

    @Test("VoiceOver steps the one time from its title, and each day's from its line")
    func timesSpoken() throws {
        var steps: [String] = []
        let onStep = { (line: Int, key: StepKey) in steps.append("\(line) \(key)") }
        let one = try AccessibilityTree.nodes(
            of: times(.constant, onStep: onStep).frame(width: Self.width),
        )
        let title = try #require(one.first {
            $0.accessibilityLabel == "Every training day"
                && $0.accessibilityTraits.contains(.adjustable)
        })
        #expect(title.accessibilityValue == "6:00\u{A0}PM")
        title.accessibilityIncrement()
        let each = try AccessibilityTree.nodes(
            of: times(.variable, onStep: onStep).frame(width: Self.width),
        )
        let tuesday = try #require(each.first { $0.accessibilityLabel == "Tuesday" })
        #expect(tuesday.accessibilityValue == "7:00\u{A0}AM")
        tuesday.accessibilityDecrement()
        #expect(steps == ["1 increase", "2 decrease"])
        // None: no key and no ruler left behind.
        let none = try AccessibilityTree.nodes(of: times(.none).frame(width: Self.width))
        #expect(none.allSatisfy { !["Decrease", "Increase"].contains($0.accessibilityLabel) })
    }

    /// Made anew, the title fades in over itself as the one before fades out.
    @Test("From no time to one, the title stays the view it was")
    func titleStays() throws {
        let host = UIHostingController(rootView: times(.none))
        let window = UIWindow.sceneless(hosting: host, at: .large)
        defer { window.isHidden = true }
        try AccessibilityTree.whileOn {
            let title = {
                window.settle()
                return AccessibilityTree.nodes(under: host.view)
                    .first { $0.accessibilityLabel == "Every training day" }
            }
            let before = try #require(title())
            host.rootView = times(.constant)
            let after = try #require(title())
            #expect(after.accessibilityValue == "6:00\u{A0}PM")
            #expect(after === before)
        }
    }
}

#endif
