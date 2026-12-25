import SwiftUI

/// Under next time's numbers, an outlined button that sets them all at once: what a tap does over
/// the numbers it sets, "Use what you did" over "6, 5, 4 reps".
/// Two values, "6, 5, 4 reps · 55, 55, 50 lb", go one over the other at the accessibility sizes.
public struct PlanOffer: View {
    private let title: String
    private let numbers: String
    private let action: () -> Void

    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    public init(_ title: String, numbers: String, action: @escaping () -> Void) {
        self.title = title
        self.numbers = numbers
        self.action = action
    }

    private var shown: String {
        dynamicTypeSize.isAccessibilitySize ? numbers.replacing(" · ", with: "\n") : numbers
    }

    public var body: some View {
        Button(action: action) {
            VStack(spacing: Spacing.xxs) {
                Text(title)
                    .font(.ppRowTitle)
                    .foregroundStyle(.pp(.textPrimary))
                Text(AttributedString.monoNumbers(shown, font: .ppRowDetailNumber))
                    .font(.ppRowDetail)
                    .foregroundStyle(.pp(.textSecondary))
            }
            .multilineTextAlignment(.center)
            .contentTransition(.opacity)
            .padding(.horizontal, ValueRowFill.inset)
            .padding(.vertical, Spacing.sm + Spacing.xs)
            .frame(maxWidth: .infinity, minHeight: Touch.minimum)
        }
        .buttonStyle(PlanOfferStyle())
        .accessibilityLabel("\(title), \(numbers)")
    }
}

private struct PlanOfferStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        let shape = RoundedRectangle(cornerRadius: ValueRowFill.cornerRadius)
        configuration.label
            .background { shape.strokeBorder(.pp(.rail), lineWidth: 1.5) }
            .contentShape(shape)
            .keyPress(isPressed: configuration.isPressed)
    }
}

#Preview {
    VStack(spacing: Spacing.md) {
        PlanOffer("Use what you did", numbers: "6, 5, 4 reps") { }
        PlanOffer("Go back to the plan", numbers: "8, 8, 8 reps · 135, 135, 135 lb") { }
    }
    .padding(Spacing.md)
    .background(Color.pp(.background))
}
