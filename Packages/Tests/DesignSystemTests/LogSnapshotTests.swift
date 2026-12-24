// Runs only where UIKit exists, so `swift test` on macOS compiles it away and stays fast.
#if canImport(UIKit) && !os(watchOS)

import Foundation
import SwiftUI
import Testing
@testable import DesignSystem

/// Log, built from the components `LogScreen` composes it from; an opened workout is
/// `FinishedSnapshotTests`'. The screen lives in the app, which has no test target; its bar is
/// system chrome, checked on the simulator.
@Suite("Log")
struct LogSnapshotTests {
    private static let screenWidth: CGFloat = 390

    /// Four weeks starting on a Sunday, today the 27th square, the days after it hidden.
    private static func weeks(done: Set<Int>) -> [[DayGrid.Square]] {
        let start = Date(timeIntervalSinceReferenceDate: 0)
        return (0 ..< 4).map { week in
            (0 ..< 7).map { day in
                let index = week * 7 + day
                return DayGrid.Square(
                    id: start.addingTimeInterval(Double(index) * 86400),
                    number: "\((index + 24) % 31 + 1)",
                    isDone: done.contains(index),
                    isToday: index == 26,
                    isShown: index <= 26,
                    spoken: "Day \(index)",
                )
            }
        }
    }

    private static let initials = ["S", "M", "T", "W", "T", "F", "S"]

    /// A line of Log's, in secondary text.
    private func line(_ text: String) -> some View {
        line(AttributedString(text))
    }

    private func line(_ text: AttributedString) -> some View {
        Text(text)
            .font(.ppRowDetail)
            .foregroundStyle(.pp(.textSecondary))
    }

    private func screen(@ViewBuilder _ content: () -> some View) -> some View {
        VStack(alignment: .leading, spacing: 0, content: content)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(Spacing.md)
            .background(Color.pp(.background))
    }

    /// The last four weeks of `weeks(done:)`, after two older ones scrolled out above them.
    private func calendar(done: Set<Int>) -> some View {
        let shown = Self.weeks(done: done)
        let week: TimeInterval = 7 * 86400
        let start = Date(timeIntervalSinceReferenceDate: 0)
        return DayCalendar(
            initials: Self.initials,
            weeks: (-2 ..< 4).map { start.addingTimeInterval(Double($0) * week) },
            count: 4,
            first: .constant(nil),
        ) { first in
            let index = Int(first.timeIntervalSince(start) / week)
            guard index < 0 else { return shown[index] }
            return (0 ..< 7).map { day in
                DayGrid.Square(
                    id: first.addingTimeInterval(Double(day) * 86400),
                    number: "0",
                    isDone: true,
                    isToday: false,
                    isShown: true,
                    spoken: "Older",
                )
            }
        }
    }

    /// Log's top, less the month across from the count: the count, its number purple, and the
    /// calendar.
    private func logTop(count: Int, done: Set<Int>) -> some View {
        var text = AttributedString.monoNumbers("\(count) workouts", font: .ppRowDetailNumber)
        if let range = text.range(of: "\(count)") {
            text[range].foregroundColor = .pp(.done)
        }
        return VStack(alignment: .leading, spacing: 0) {
            line(text)
                .padding(.bottom, Spacing.md)
            calendar(done: done)
                .padding(.bottom, Spacing.lg)
        }
    }

    @Test("The calendar, today outlined, then each workout, a long name wrapping")
    func log() {
        let view = screen {
            logTop(count: 5, done: [5, 12, 19, 24, 26])
            ForEach(
                [
                    ("Upper body", "Sat, Nov 21 · 51 min"),
                    (
                        "Legs, core, and a long finisher of carries and sled pushes",
                        "Thu, Nov 19 · 44 min",
                    ),
                    ("New workout", "Tue, Nov 17 · 22 min"),
                ],
                id: \.0,
            ) { name, detail in
                LogRow(name, detail: detail, spoken: name)
                    .overlay(alignment: .bottom) { RowLine() }
            }
        }
        assertThemedSnapshots(of: view, width: Self.screenWidth)
    }

    @Test("With nothing logged: the empty calendar, its line, and Go to Workouts")
    func emptyLog() {
        let view = screen {
            logTop(count: 0, done: [])
            VStack(spacing: Spacing.md) {
                line("Today is a good day to go from 0 to 1.")
                    .multilineTextAlignment(.center)
                Button("Go to Workouts") { }
                    .buttonStyle(.pill)
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, Spacing.xl)
        }
        assertThemedSnapshots(of: view, width: Self.screenWidth)
    }

    @Test("A workout opened: a gain in green, Same, First time, a drop, and a note")
    func exercises() {
        let view = screen {
            LogRow(
                "Dumbbell bench press",
                tag: .gain("+5 lb"),
                figures: "10 × 30 lb/side · 10 × 30 lb/side · 10 × 30 lb/side",
                spoken: "Dumbbell bench press",
            )
            .overlay(alignment: .bottom) { RowLine() }
            LogRow(
                "Barbell back squat",
                tag: .quiet("Same"),
                figures: "5 × 185 lb · 5 × 185 lb",
                spoken: "Barbell back squat",
            )
            .overlay(alignment: .bottom) { RowLine() }
            LogRow(
                "Chin-up",
                tag: .quiet("First time"),
                figures: "6 · 6",
                spoken: "Chin-up",
            )
            .overlay(alignment: .bottom) { RowLine() }
            LogRow(
                "Side plank",
                tag: .quiet("\u{2212}0:05"),
                figures: "0:40/0:45 · 0:45/0:45",
                detail: "Per side. Set 1 planned at 0:45.",
                spoken: "Side plank",
            )
            .overlay(alignment: .bottom) { RowLine() }
        }
        assertThemedSnapshots(of: view, width: Self.screenWidth)
    }
}

#endif
