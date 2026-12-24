import SwiftUI

/// A workout on a muscle group's screen: its name, and under it the exercises that put it there,
/// both wrapping; at the trailing edge, given one, when it is next, in the words and color its
/// Workouts row uses (`WorkoutRow.Next`). A forward chevron after it says a tap goes to it, as
/// `InfoRow`'s does; the caller makes it a button. At least a tap target tall. VoiceOver reads it
/// as one element, `spoken`. Where the name and the day don't fit on one line, and at the
/// accessibility sizes, the day goes under the exercises.
public struct TrainedByRow: View {
    private let name: String
    private let exercises: String
    private let next: WorkoutRow.Next?
    private let spoken: String

    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    public init(_ name: String, exercises: String, next: WorkoutRow.Next? = nil, spoken: String) {
        self.name = name
        self.exercises = exercises
        self.next = next
        self.spoken = spoken
    }

    public var body: some View {
        HStack(spacing: Spacing.sm) {
            Group {
                if dynamicTypeSize.isAccessibilitySize {
                    stacked
                } else {
                    ViewThatFits(in: .horizontal) {
                        beside
                        stacked
                    }
                }
            }
            .multilineTextAlignment(.leading)
            .frame(maxWidth: .infinity, alignment: .leading)
            Image(systemName: "chevron.forward")
                .font(.ppCaption.weight(.semibold))
                .foregroundStyle(.pp(.textSecondary))
                .accessibilityHidden(true)
        }
        .padding(.vertical, Spacing.sm + Spacing.xs)
        .frame(minHeight: Touch.minimum)
        .contentShape(.rect)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(spoken)
    }

    /// The day at the end of the name's line, where both fit on it whole.
    private var beside: some View {
        VStack(alignment: .leading, spacing: Spacing.xxs) {
            HStack(alignment: .firstTextBaseline, spacing: Spacing.sm) {
                nameText
                Spacer(minLength: 0)
                day
            }
            exercisesText
                // Wraps under them, so it has no say in whether they fit.
                .frame(idealWidth: 0, maxWidth: .infinity, alignment: .leading)
        }
    }

    private var stacked: some View {
        VStack(alignment: .leading, spacing: Spacing.xxs) {
            nameText
            exercisesText
            day
        }
    }

    private var nameText: some View {
        Text(name)
            .font(.ppWorkoutName)
            .foregroundStyle(.pp(.textPrimary))
    }

    private var exercisesText: some View {
        Text(exercises)
            .font(.ppRowDetail)
            .foregroundStyle(.pp(.textSecondary))
    }

    private var day: some View {
        next.map { next in
            Text(next.words)
                .font(.ppRowDetail.weight(next.weight))
                .foregroundStyle(.pp(next.color))
        }
    }
}

#Preview {
    Card("Workouts with core") {
        TrainedByRow(
            "Full body",
            exercises: "Plank, Dead bug",
            next: .up("Today"),
            spoken: "Full body",
        )
        RowLine()
        TrainedByRow(
            "Legs and core",
            exercises: "Hanging knee raise",
            next: .coming("Thursday"),
            spoken: "Legs",
        )
        RowLine()
        TrainedByRow("Morning stretch", exercises: "Side plank", spoken: "Morning stretch")
    }
    .padding(Spacing.md)
    .background(Color.pp(.background))
}
