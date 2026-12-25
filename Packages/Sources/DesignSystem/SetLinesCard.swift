import SwiftUI

/// One number of an exercise's sets, "Reps", with a line for each set between its own − and +
/// keys, and one ruler under the line picked: a `ValueRow` open on Variable, without its value and
/// its choice, for sets already done, each at its own number.
public struct SetLinesCard: View {
    private let steps: SetSteps

    /// `lines` are numbered from 1.
    public init(
        label: String,
        isTime: Bool = false,
        lines: [SetSteps.Line],
        onStep: @escaping (SetSteps.Line.ID, StepKey) -> Void,
    ) {
        steps = SetSteps(
            label: label,
            isTime: isTime,
            isVariable: .constant(true),
            lines: lines,
            onStep: onStep,
        )
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(steps.label)
                .font(.ppRowTitle)
                .foregroundStyle(.pp(.textPrimary))
                .accessibilityAddTraits(.isHeader)
                .padding(.horizontal, ValueRowFill.inset)
                .padding(.top, ValueRowFill.inset)
                .padding(.bottom, Spacing.sm)
            SetStepLines(steps: steps, isOpen: true)
                .padding([.bottom, .horizontal], ValueRowFill.controlInset)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .valueRowFill()
        .sensoryFeedback(.picked, trigger: steps.lines.map(\.number))
        .accessibilityElement(children: .contain)
        .accessibilityLabel(steps.label)
    }
}

#Preview {
    @Previewable @State var reps = [12, 10, 8]
    SetLinesCard(
        label: "Reps",
        lines: reps.enumerated().map { index, reps in
            .init(
                id: index + 1,
                name: "Set \(index + 1)",
                value: "\(reps)",
                number: Double(reps),
                spokenValue: "\(reps) reps",
                canDecrease: true,
                canIncrease: true,
            )
        },
        onStep: { set, key in reps[set - 1] += key == .increase ? 1 : -1 },
    )
    .padding()
    .background(Color.pp(.background))
}
