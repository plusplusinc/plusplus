import SwiftUI

/// An exercise on a muscle group's screen: its name, and at the trailing edge its sets, "9 sets",
/// the number purple, or all gray at 0; under the name, how it went last time, the figure purple
/// and the rest
/// gray, "0:45 · Tue, Dec 8", or the gray words alone. A forward chevron after them says a tap
/// goes to it, as `TrainedByRow`'s does; the caller makes it a button. VoiceOver reads it as one
/// element, `spoken`. At the accessibility sizes the count moves under the name.
public struct SetsRow: View {
    private let name: String
    private let sets: Int
    private let setsText: String
    private let figure: String?
    private let detail: String
    private let spoken: String

    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    public init(
        _ name: String,
        sets: Int,
        setsText: String,
        figure: String? = nil,
        detail: String,
        spoken: String,
    ) {
        self.name = name
        self.sets = sets
        self.setsText = setsText
        self.figure = figure
        self.detail = detail
        self.spoken = spoken
    }

    public var body: some View {
        HStack(spacing: Spacing.sm) {
            VStack(alignment: .leading, spacing: Spacing.xxs) {
                nameAndCount
                Text(line)
                    .font(.ppRowDetail)
                    .foregroundStyle(.pp(.textSecondary))
                    .multilineTextAlignment(.leading)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            Image(systemName: "chevron.forward")
                .font(.ppCaption.weight(.semibold))
                .foregroundStyle(.pp(.textSecondary))
                .accessibilityHidden(true)
        }
        .padding(.vertical, Spacing.sm + Spacing.xs)
        .contentShape(.rect)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(spoken)
    }

    private var nameAndCount: some View {
        let layout = dynamicTypeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: Spacing.xxs))
            : AnyLayout(HStackLayout(alignment: .firstTextBaseline, spacing: Spacing.sm))
        return layout {
            Text(name)
                .font(.ppWorkoutName)
                .foregroundStyle(.pp(.textPrimary))
                .multilineTextAlignment(.leading)
                .frame(maxWidth: .infinity, alignment: .leading)
            Text(AttributedString.monoNumbers(
                setsText,
                font: .ppRowDetailNumber,
                color: sets > 0 ? .done : .textSecondary,
            ))
            .font(.ppRowDetail)
            .foregroundStyle(.pp(.textSecondary))
            .fixedSize()
        }
    }

    private var line: AttributedString {
        let words = AttributedString.monoNumbers(detail, font: .ppRowDetailNumber)
        guard let figure else { return words }
        var done = AttributedString.monoNumbers(figure, font: .ppRowDetailNumber)
        done.foregroundColor = .pp(.done)
        return done + AttributedString(" · ") + words
    }
}

#Preview {
    Card("Your core exercises") {
        SetsRow(
            "Plank",
            sets: 3,
            setsText: "3 sets",
            figure: "0:45",
            detail: "Tue, Dec 8",
            spoken: "Plank",
        )
        RowLine()
        SetsRow("Dead bug", sets: 0, setsText: "0 sets", detail: "Not done yet", spoken: "Dead bug")
    }
    .padding(Spacing.md)
    .background(Color.pp(.background))
}
