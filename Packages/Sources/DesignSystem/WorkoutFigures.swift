import SwiftUI

/// A finished workout in large figures, each over what it counts: how long it took, the sets
/// done, its number in done's purple, and with a heart rate, its average. Each starts a third of
/// the way across from the last, whichever are there, so none moves for another. A number too
/// wide for its third is set smaller; at the accessibility sizes the figures stack, each with its
/// words after it. VoiceOver reads them as one element, `spoken`.
public struct WorkoutFigures: View {
    public struct Figure: Hashable {
        let number: String
        let unit: String

        public init(_ number: String, _ unit: String) {
            self.number = number
            self.unit = unit
        }
    }

    private let length: Figure
    private let sets: Figure
    private let heartRate: Figure?
    private let spoken: String

    @ScaledMetric(relativeTo: .largeTitle) private var size: CGFloat = 34
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    public init(length: Figure, sets: Figure, heartRate: Figure? = nil, spoken: String) {
        self.length = length
        self.sets = sets
        self.heartRate = heartRate
        self.spoken = spoken
    }

    public var body: some View {
        Group {
            if dynamicTypeSize.isAccessibilitySize {
                FigureRows(gap: Spacing.sm, spacing: Spacing.md) { figures }
            } else {
                HStack(alignment: .top, spacing: Spacing.md) {
                    column(length)
                    column(sets, color: .done)
                    if let heartRate {
                        column(heartRate)
                    } else {
                        Color.clear.frame(maxWidth: .infinity, maxHeight: 0)
                    }
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(spoken)
    }

    @ViewBuilder private var figures: some View {
        number(length)
        unit(length)
        number(sets, color: .done)
        unit(sets)
        if let heartRate {
            number(heartRate)
            unit(heartRate)
        }
    }

    private func column(_ figure: Figure, color: ColorToken = .textPrimary) -> some View {
        VStack(alignment: .leading, spacing: Spacing.sm) {
            number(figure, color: color)
            unit(figure)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func number(_ figure: Figure, color: ColorToken = .textPrimary) -> some View {
        Text(figure.number)
            .font(.system(size: size, weight: .bold, design: .monospaced))
            .foregroundStyle(.pp(color))
            .lineLimit(1)
            .minimumScaleFactor(0.6)
            .figureBox(size: size)
    }

    private func unit(_ figure: Figure) -> some View {
        Text(figure.unit)
            .font(.ppCaption)
            .foregroundStyle(.pp(.textSecondary))
    }
}

#Preview {
    VStack(alignment: .leading, spacing: Spacing.xl) {
        WorkoutFigures(
            length: .init("42", "minutes"),
            sets: .init("9", "sets"),
            heartRate: .init("132", "avg bpm"),
            spoken: "42 minutes",
        )
        WorkoutFigures(length: .init("1:05", "hours"), sets: .init("24", "sets"), spoken: "1 hour")
    }
    .padding(Spacing.md)
    .background(Color.pp(.background))
}
