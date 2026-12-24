import SwiftUI

/// The label of a button that opens a finished workout: its name over its day, a forward chevron
/// trailing, then a line for each exercise given, its sets trailing with their number purple. At
/// the accessibility sizes an exercise's sets move under its name. VoiceOver reads it all as one
/// element, `spoken`.
public struct DoneWorkout: View {
    /// An exercise done in it.
    public struct Exercise: Identifiable, Sendable {
        public let id: String
        public let name: String
        /// "3 sets".
        public let sets: String

        public init(id: String, name: String, sets: String) {
            self.id = id
            self.name = name
            self.sets = sets
        }
    }

    private let name: String
    private let day: String
    private let exercises: [Exercise]
    private let spoken: String

    @Environment(\.dynamicTypeSize) private var typeSize

    public init(_ name: String, day: String, exercises: [Exercise], spoken: String) {
        self.name = name
        self.day = day
        self.exercises = exercises
        self.spoken = spoken
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: Spacing.sm) {
                VStack(alignment: .leading, spacing: Spacing.xxs) {
                    Text(name)
                        .font(.ppRowTitle)
                        .foregroundStyle(.pp(.textPrimary))
                    Text(AttributedString.monoNumbers(day, font: .ppRowDetailNumber))
                        .font(.ppRowDetail)
                        .foregroundStyle(.pp(.textSecondary))
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                Image(systemName: "chevron.forward")
                    .font(.ppCaption.weight(.semibold))
                    .foregroundStyle(.pp(.textSecondary))
            }
            .padding(.bottom, Spacing.sm + Spacing.xs)
            ForEach(exercises) { exercise in
                line(exercise)
                    .overlay(alignment: .top) { RowLine() }
            }
        }
        .multilineTextAlignment(.leading)
        .contentShape(.rect)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(spoken)
    }

    private func line(_ exercise: Exercise) -> some View {
        let layout = typeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: Spacing.xxs))
            : AnyLayout(HStackLayout(alignment: .firstTextBaseline, spacing: Spacing.sm))
        return layout {
            Text(exercise.name)
                .font(.ppDoneExercise)
                .foregroundStyle(.pp(.textPrimary))
                .frame(maxWidth: .infinity, alignment: .leading)
            Text(AttributedString.monoNumbers(
                exercise.sets,
                font: .ppRowDetailNumber,
                color: .pp(.done),
            ))
            .font(.ppRowDetail)
            .foregroundStyle(.pp(.textSecondary))
            .fixedSize()
        }
        .padding(.vertical, Spacing.sm + Spacing.xs)
    }
}

#Preview {
    DoneWorkout(
        "Leg day",
        day: "Tue, Dec 22",
        exercises: [
            .init(id: "squat", name: "Goblet squat", sets: "3 sets"),
            .init(id: "raise", name: "Calf raise", sets: "1 set"),
        ],
        spoken: "Leg day",
    )
    .padding(Spacing.md)
    .background(Color.pp(.background))
}
