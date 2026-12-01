// Runs only where UIKit exists, so `swift test` on macOS compiles it away and stays fast.
#if canImport(UIKit) && !os(watchOS)

import SwiftUI
import Testing
@testable import DesignSystem

/// Routine's two cards, from plain values: Workouts' rows on a card under its caption, and
/// Coming up's dated list, "Today" green, then the same card empty with its one line. On
/// Void's black the card rises a step instead of sinking.
@Suite("Headed card and Coming up, drawn")
struct HeadedCardSnapshotTests {
    private static let entries: [ComingUpList.Entry] = [
        .init(date: "Today", spokenDate: "Today", isToday: true, workout: "Pull"),
        .init(date: "Thu 3", spokenDate: "Thursday, December 3", workout: "Legs"),
        .init(date: "Fri 4", spokenDate: "Friday, December 4", workout: "Push"),
        .init(date: "Mon 14", spokenDate: "Monday, December 14", workout: "Pull"),
    ]

    private func page(coming: [ComingUpList.Entry] = Self.entries) -> some View {
        VStack(spacing: Spacing.lg) {
            HeadedCard("Workouts") {
                OrderRow(
                    place: 1,
                    title: "Push",
                    length: "45 min",
                    exercises: ["Bench press", "Overhead press", "Incline dumbbell press"],
                )
                OrderRow(
                    place: 2,
                    title: "Pull",
                    lead: "Up next",
                    isUp: true,
                    length: "40 min",
                    exercises: ["Pull-up", "Barbell row"],
                )
                // As Routine's "Add workout", last, its + in the grips' place, with no line under
                // it.
                HStack(spacing: 0) {
                    GripPlace {
                        Image(systemName: "plus").foregroundStyle(.pp(.accent))
                    }
                    Text("Add workout")
                        .font(.ppWorkoutName)
                        .foregroundStyle(.pp(.textPrimary))
                }
                .padding(.vertical, Spacing.md)
            }
            HeadedCard("Coming up") {
                ComingUpList(coming, emptyNote: "Nothing coming up")
            }
        }
        .padding(Spacing.md)
        .background(Color.pp(.background))
    }

    @Test("Workouts and Coming up on their cards, captions on the cards' content")
    func cards() {
        assertThemedSnapshots(of: page(), width: 390)
    }

    @Test("Coming up with nothing to list shows its one line")
    func empty() {
        assertThemedSnapshots(of: page(coming: []), width: 390, atLargestSize: false)
    }

    @Test("On Void, the cards rise a step off the black")
    func void() {
        assertThemedSnapshots(
            of: page().environment(\.isVoid, true),
            width: 390,
            atLargestSize: false,
        )
    }
}

#endif
