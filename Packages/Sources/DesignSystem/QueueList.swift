import SwiftUI

/// Routine's Queue, the rows of a `HeadedCard`: a day a row, its date in SF Mono, gray
/// ("Thu 3"), or "Today" in green, then the workout's name, with no time and nothing to tap.
/// The dates sit in one column as wide as the widest of them, as the system lays them out, so
/// the names line up; at the accessibility sizes the date sits above the name instead. A line
/// between rows, none under the last. With no rows, `emptyNote` alone, gray, in a row's room.
///
/// Rows keep their places by position, so a change of plan rewrites them where they stand and
/// nothing above moves; the list grows or shrinks at its end. VoiceOver reads each row as one
/// element, its spoken date and then its workout.
public struct QueueList: View {
    /// A day and its workout, as shown.
    public struct Entry: Equatable {
        let date: String
        let spokenDate: String
        let isToday: Bool
        let workout: String

        public init(date: String, spokenDate: String, isToday: Bool = false, workout: String) {
            self.date = date
            self.spokenDate = spokenDate
            self.isToday = isToday
            self.workout = workout
        }
    }

    private let entries: [Entry]
    private let emptyNote: String
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    public init(_ entries: [Entry], emptyNote: String) {
        self.entries = entries
        self.emptyNote = emptyNote
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            if entries.isEmpty {
                Text(emptyNote)
                    .font(.ppRowDetail)
                    .foregroundStyle(.pp(.textSecondary))
                    .padding(.vertical, Self.rowInset)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            ForEach(Array(entries.enumerated()), id: \.offset) { index, entry in
                row(entry, isLast: index == entries.count - 1)
            }
        }
        .padding(.vertical, Spacing.xs)
    }

    private func row(_ entry: Entry, isLast: Bool) -> some View {
        let date = Text(entry.date)
            .font(.ppRowDetailNumber)
            .foregroundStyle(.pp(entry.isToday ? .accent : .textSecondary))
        let workout = Text(entry.workout)
            .font(.ppRowDetail)
            .foregroundStyle(.pp(.textPrimary))
            .frame(maxWidth: .infinity, alignment: .leading)
        return Group {
            if dynamicTypeSize.isAccessibilitySize {
                VStack(alignment: .leading, spacing: Spacing.xxs) {
                    date
                    workout
                }
            } else {
                HStack(alignment: .firstTextBaseline, spacing: Spacing.md) {
                    // Every date, hidden, so the column is as wide as the widest.
                    ZStack(alignment: .leading) {
                        ForEach(Set(entries.map(\.date)).sorted(), id: \.self) {
                            Text($0).font(.ppRowDetailNumber).hidden()
                        }
                        date
                    }
                    .fixedSize()
                    workout
                }
            }
        }
        .padding(.vertical, Self.rowInset)
        .overlay(alignment: .bottom) { RowLine().opacity(isLast ? 0 : 1) }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(entry.spokenDate), \(entry.workout)")
    }

    /// A row's room above and below its line, a little under a workout row's, as a list of
    /// short lines.
    private static let rowInset = Spacing.sm + Spacing.xs
}

#Preview {
    HeadedCard("Queue") {
        QueueList([
            .init(date: "Today", spokenDate: "Today", isToday: true, workout: "Pull"),
            .init(date: "Thu 3", spokenDate: "Thursday, December 3", workout: "Legs"),
            .init(date: "Fri 4", spokenDate: "Friday, December 4", workout: "Push"),
            .init(date: "Mon 14", spokenDate: "Monday, December 14", workout: "Pull"),
        ], emptyNote: "Choose a day to line the workouts up")
    }
    .padding(.horizontal, Spacing.md)
    .frame(maxHeight: .infinity, alignment: .top)
    .background(Color.pp(.background))
}
