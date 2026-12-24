import SwiftUI

/// A finished workout's length, large, with its heart rate beside it where there is any: the
/// length's numbers as large as the current exercise's (`CurrentFigure`), each with its unit
/// after it on the baseline, "42 min", "1 hr 5 min"; and trailing, each small figure over what
/// it is, "124" over "avg bpm". Where the two don't fit side by side, the small ones go under.
/// VoiceOver reads it all as one element, `spoken`.
public struct WorkoutFigures: View {
    public struct Figure: Hashable {
        let number: String
        let unit: String

        public init(_ number: String, _ unit: String) {
            self.number = number
            self.unit = unit
        }
    }

    private let length: [Figure]
    private let small: [Figure]
    private let spoken: String

    @ScaledMetric(relativeTo: CurrentFigure.textStyle) private var size = CurrentFigure.size
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    public init(length: [Figure], small: [Figure] = [], spoken: String) {
        self.length = length
        self.small = small
        self.spoken = spoken
    }

    public var body: some View {
        LineOrStack(spacing: Spacing.md) {
            large
            HStack(alignment: .top, spacing: Spacing.md) {
                ForEach(small, id: \.self) { figure in
                    VStack(alignment: smallAlignment, spacing: Spacing.xxs) {
                        Text(figure.number)
                            .font(.ppRowTitleNumber)
                            .foregroundStyle(.pp(.textPrimary))
                        Text(figure.unit)
                            .font(.ppCaption)
                            .foregroundStyle(.pp(.textSecondary))
                    }
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(spoken)
    }

    /// Trailing at the screen's edge, leading once the text is large enough to put them under.
    private var smallAlignment: HorizontalAlignment {
        dynamicTypeSize.isAccessibilitySize ? .leading : .trailing
    }

    @ViewBuilder private var large: some View {
        if dynamicTypeSize.isAccessibilitySize {
            FigureRows(gap: Spacing.sm, spacing: Spacing.md) { figures }
        } else {
            HStack(alignment: .firstTextBaseline, spacing: Spacing.lg) {
                ForEach(length, id: \.self) { figure in
                    HStack(alignment: .firstTextBaseline, spacing: Spacing.sm) { pair(figure) }
                }
            }
        }
    }

    private var figures: some View {
        ForEach(length, id: \.self) { pair($0) }
    }

    @ViewBuilder
    private func pair(_ figure: Figure) -> some View {
        Text(figure.number)
            .font(.system(size: size, weight: .bold, design: .monospaced))
            .foregroundStyle(.pp(.textPrimary))
            .lineLimit(1)
            .minimumScaleFactor(CurrentFigures.leastScaleOverOther)
            .figureBox(size: size)
        Text(figure.unit)
            .font(.ppFigureCaption)
            .foregroundStyle(.pp(.textSecondary))
    }
}

#Preview {
    VStack(alignment: .leading, spacing: Spacing.xl) {
        WorkoutFigures(
            length: [.init("42", "min")],
            small: [.init("124", "avg bpm"), .init("161", "highest")],
            spoken: "42 minutes",
        )
        WorkoutFigures(length: [.init("1", "hr"), .init("5", "min")], spoken: "1 hour, 5 minutes")
    }
    .padding(Spacing.md)
    .background(Color.pp(.background))
}
