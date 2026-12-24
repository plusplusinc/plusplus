import SwiftUI

/// The sets in each of a few weeks, side by side, oldest first: a purple bar as tall as its share
/// of the largest, their count over it and its week's label under it, all standing on one line. A
/// week with none is a gray sliver under a gray 0. At the accessibility sizes, where the labels
/// don't fit side by side, each week is a line across, its label, count, and bar (`FillBar`).
/// VoiceOver reads each week as one element, its `spoken`.
public struct WeekBars: View {
    public struct Week: Identifiable {
        public let id: Date
        let sets: Int
        let countText: String
        let label: String
        let spoken: String

        public init(id: Date, sets: Int, countText: String, label: String, spoken: String) {
            self.id = id
            self.sets = sets
            self.countText = countText
            self.label = label
            self.spoken = spoken
        }
    }

    private let weeks: [Week]

    /// The tallest bar.
    private static let height: CGFloat = 72
    /// A week with none.
    private static let sliver: CGFloat = 4

    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @Environment(\.colorScheme) private var scheme

    public init(weeks: [Week]) {
        self.weeks = weeks
    }

    public var body: some View {
        if dynamicTypeSize.isAccessibilitySize {
            VStack(alignment: .leading, spacing: Spacing.md) {
                ForEach(weeks) { week in
                    VStack(alignment: .leading, spacing: Spacing.xs) {
                        label(week)
                        count(week)
                        FillBar(fraction: share(week))
                    }
                    .spoken(week.spoken)
                }
            }
        } else {
            HStack(alignment: .bottom, spacing: Spacing.sm) {
                ForEach(weeks) { week in
                    VStack(spacing: Spacing.xs) {
                        count(week)
                            // The tallest bar's room over every week, whichever have sets, so
                            // each group's screen starts its next part at one height.
                            .padding(.top, Self.height - barHeight(week))
                        bar(week)
                        label(week)
                            .lineLimit(1)
                            .minimumScaleFactor(0.7)
                    }
                    .frame(maxWidth: .infinity)
                    .spoken(week.spoken)
                }
            }
        }
    }

    private func share(_ week: Week) -> Double {
        let most = weeks.map(\.sets).max() ?? 0
        return most > 0 ? Double(week.sets) / Double(most) : 0
    }

    private func barHeight(_ week: Week) -> CGFloat {
        max(Self.sliver, Self.height * share(week))
    }

    private func bar(_ week: Week) -> some View {
        let height = barHeight(week)
        return RoundedRectangle(
            cornerRadius: min(Radius.sm, height / 2),
            style: .continuous,
        )
        .fill(.pp(week.sets > 0 ? .done : .faintBar(in: scheme)))
        .frame(height: height)
    }

    private func count(_ week: Week) -> some View {
        Text(week.countText)
            .font(.ppRowDetailNumber)
            .foregroundStyle(.pp(week.sets > 0 ? .done : .textSecondary))
    }

    private func label(_ week: Week) -> some View {
        Text(AttributedString.monoNumbers(week.label, font: .ppCaptionNumber))
            .font(.ppCaption)
            .foregroundStyle(.pp(.textSecondary))
    }
}

extension View {
    fileprivate func spoken(_ words: String) -> some View {
        accessibilityElement(children: .ignore)
            .accessibilityLabel(words)
    }
}

#Preview {
    WeekBars(
        weeks: [("Nov 29", 0), ("Dec 6", 9), ("Dec 13", 3), ("This week", 0)].enumerated()
            .map { index, week in
                WeekBars.Week(
                    id: Date(timeIntervalSinceReferenceDate: Double(index)),
                    sets: week.1,
                    countText: "\(week.1)",
                    label: week.0,
                    spoken: week.0,
                )
            },
    )
    .padding(Spacing.md)
    .background(Color.pp(.background))
}
