import SwiftUI

/// A finished workout in large figures, a third of the way across from each other, each over what
/// it counts: its average heart rate, where there is one, with a gray heart; how long it took; and
/// the sets done, their number in done's purple. A tap on the heart rate opens its chart, and the
/// chevron after its words turns over while that is open. A number too wide for its third is set
/// smaller; at the accessibility sizes the figures stack, each with its words after it. VoiceOver
/// reads the heart rate as a button and the rest as one element, `spoken`.
public struct WorkoutFigures: View {
    public struct Figure: Hashable {
        let number: String
        let unit: String

        public init(_ number: String, _ unit: String) {
            self.number = number
            self.unit = unit
        }
    }

    /// The average heart rate, and its chart.
    public struct HeartRate {
        let figure: Figure
        let spoken: String
        let isOpen: Bool
        let toggle: () -> Void

        public init(
            _ figure: Figure,
            spoken: String,
            isOpen: Bool,
            toggle: @escaping () -> Void,
        ) {
            self.figure = figure
            self.spoken = spoken
            self.isOpen = isOpen
            self.toggle = toggle
        }
    }

    private let heartRate: HeartRate?
    private let length: Figure
    private let sets: Figure
    private let spoken: String

    @ScaledMetric(relativeTo: .largeTitle) private var size: CGFloat = 34
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    public init(heartRate: HeartRate? = nil, length: Figure, sets: Figure, spoken: String) {
        self.heartRate = heartRate
        self.length = length
        self.sets = sets
        self.spoken = spoken
    }

    public var body: some View {
        Group {
            if dynamicTypeSize.isAccessibilitySize {
                VStack(alignment: .leading, spacing: Spacing.md) {
                    if let heartRate {
                        button(heartRate) {
                            FigureRows(gap: Spacing.sm, spacing: Spacing.md) {
                                number(heartRate.figure)
                                unit(heartRate)
                            }
                        }
                    }
                    FigureRows(gap: Spacing.sm, spacing: Spacing.md) {
                        number(length)
                        unit(length)
                        number(sets, color: .done)
                        unit(sets)
                    }
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel(spoken)
                }
            } else {
                HStack(alignment: .top, spacing: Spacing.md) {
                    if let heartRate {
                        button(heartRate) {
                            column(heartRate.figure) { unit(heartRate) }
                        }
                    }
                    column(length) { unit(length) }
                        .accessibilityElement(children: .ignore)
                        .accessibilityLabel(spoken)
                    column(sets, color: .done) { unit(sets) }
                        .accessibilityHidden(true)
                    if heartRate == nil {
                        Color.clear.frame(maxWidth: .infinity, maxHeight: 0)
                    }
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func button(
        _ heartRate: HeartRate,
        @ViewBuilder label: () -> some View,
    ) -> some View {
        Button(action: heartRate.toggle) {
            label()
                .contentShape(.rect.inset(by: -Spacing.sm))
        }
        .buttonStyle(HeartRateFigureStyle())
        .accessibilityLabel(heartRate.spoken)
        .accessibilityValue(heartRate.isOpen ? "Expanded" : "Collapsed")
        .accessibilityHint(heartRate.isOpen ? "Hides its chart" : "Shows its chart")
    }

    private func column(
        _ figure: Figure,
        color: ColorToken = .textPrimary,
        @ViewBuilder unit: () -> some View,
    ) -> some View {
        VStack(alignment: .leading, spacing: Spacing.sm) {
            number(figure, color: color)
            unit()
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

    private func unit(_ heartRate: HeartRate) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: Spacing.xs) {
            Image(systemName: "heart.fill")
                .imageScale(.small)
            Text(heartRate.figure.unit)
                .lineLimit(1)
            Image(systemName: "chevron.down")
                .font(.ppCaption.weight(.semibold))
                .imageScale(.small)
                .rotationEffect(.degrees(heartRate.isOpen ? -180 : 0))
        }
        .font(.ppCaption)
        .foregroundStyle(.pp(.textSecondary))
    }
}

/// It dims under a finger, as a key does (`keyPress(isPressed:)`).
private struct HeartRateFigureStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .keyPress(isPressed: configuration.isPressed)
    }
}

#Preview {
    VStack(alignment: .leading, spacing: Spacing.xl) {
        WorkoutFigures(
            heartRate: .init(.init("126", "avg bpm"), spoken: "", isOpen: false) { },
            length: .init("42", "minutes"),
            sets: .init("9", "sets"),
            spoken: "42",
        )
        WorkoutFigures(length: .init("1:05", "hours"), sets: .init("24", "sets"), spoken: "1 hour")
    }
    .padding(Spacing.md)
    .background(Color.pp(.background))
}
