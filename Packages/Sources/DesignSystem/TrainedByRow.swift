import SwiftUI

/// A workout in what a Balance row opens: its name, wrapping, and under it how many sets it gives
/// the muscle group and, given one, when it is next, in the words and color its Workouts row
/// uses (`WorkoutRow.Next`). A forward chevron at its trailing edge says a tap goes to it, as
/// `InfoRow`'s does; the caller makes it a button. At least a tap target tall. VoiceOver reads it
/// as one element, `spoken`.
public struct TrainedByRow: View {
    private let name: String
    private let sets: String
    private let next: WorkoutRow.Next?
    private let spoken: String

    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    public init(_ name: String, sets: String, next: WorkoutRow.Next? = nil, spoken: String) {
        self.name = name
        self.sets = sets
        self.next = next
        self.spoken = spoken
    }

    public var body: some View {
        HStack(spacing: Spacing.sm) {
            VStack(alignment: .leading, spacing: Spacing.xxs) {
                Text(name)
                    .font(.ppWorkoutName)
                    .foregroundStyle(.pp(.textPrimary))
                Text(detail)
                    .font(.ppRowDetail)
                    .foregroundStyle(.pp(.textSecondary))
            }
            .multilineTextAlignment(.leading)
            .frame(maxWidth: .infinity, alignment: .leading)
            Image(systemName: "chevron.forward")
                .font(.ppCaption.weight(.semibold))
                .foregroundStyle(.pp(.textSecondary))
                .accessibilityHidden(true)
        }
        .padding(.vertical, Spacing.sm)
        .frame(minHeight: Touch.minimum)
        .contentShape(.rect)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(spoken)
    }

    /// "9 sets · Thursday", the day in its own color, and on a line of its own at the accessibility
    /// sizes, where the dot would wrap to the start or end of a line.
    private var detail: AttributedString {
        var text = AttributedString.monoNumbers(sets, font: .ppRowDetailNumber)
        if let next {
            var day = AttributedString(next.words)
            day.foregroundColor = .pp(next.color)
            day.font = .ppRowDetail.weight(next.weight)
            text += AttributedString(dynamicTypeSize.isAccessibilitySize ? "\n" : " · ") + day
        }
        return text
    }
}

#Preview {
    Card("Core") {
        TrainedByRow("Full body", sets: "9 sets", next: .up("Today"), spoken: "Full body")
        RowLine()
        TrainedByRow("Legs and core", sets: "6 sets", next: .coming("Thursday"), spoken: "Legs")
        RowLine()
        TrainedByRow("Morning stretch", sets: "2 sets", spoken: "Morning stretch")
    }
    .padding(Spacing.md)
    .background(Color.pp(.background))
}
