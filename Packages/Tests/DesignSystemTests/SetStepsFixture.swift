import SwiftUI
@testable import DesignSystem

/// A value row whose sets can differ, as the exercise's sheet makes it.
@MainActor
struct SetStepsFixture {
    var label = "Reps"
    var word = "Set"
    var isVariable = true
    var values = ["12", "10", "8"]
    /// Under the values: what each number is, for a row with a ruler.
    var unit = "reps"
    var hasRuler = false
    var isTime = false
    var onVary: (Bool) -> Void = { _ in }
    var onStep: (Int, StepKey) -> Void = { _, _ in }

    static func weight(isVariable: Bool = true) -> Self {
        Self(
            label: "Weight",
            isVariable: isVariable,
            values: isVariable ? ["30.0", "35.0", "40.0"] : ["35.0", "35.0", "35.0"],
            unit: "pounds",
            hasRuler: true,
        )
    }

    var steps: SetSteps {
        SetSteps(
            label: label,
            isTime: isTime,
            isVariable: Binding { isVariable } set: { onVary($0) },
            lines: values.enumerated().map { index, value in
                let number = Double(value) ?? 0
                return SetSteps.Line(
                    id: index + 1,
                    name: "\(word) \(index + 1)",
                    value: value,
                    number: number,
                    spokenValue: "\(value) \(unit)",
                    canDecrease: true,
                    canIncrease: true,
                    ruler: hasRuler ? ValueRuler(value: number, range: 0 ... 1000) { _ in } : nil,
                )
            },
            onStep: onStep,
        )
    }

    /// The lines alone, on a row's fill, with `picked` on the card.
    func lines(picked: Int) -> some View {
        SetStepLines(steps: steps, isOpen: true, picked: picked)
            .padding(Spacing.sm)
            .valueRowFill()
    }

    /// The whole row, reading `value`.
    func row(_ value: String, isOpen: Bool = true) -> some View {
        ValueRow(
            label: label,
            value: RowValue(value),
            number: Double(values[0]) ?? 0,
            spokenValue: value,
            isOpen: isOpen,
            canDecrease: !isVariable,
            canIncrease: !isVariable,
            onToggle: { },
            onStep: { _ in },
            ruler: hasRuler ? ValueRuler(value: 35, range: 0 ... 1000) { _ in } : nil,
            sets: steps,
            accessory: EmptyView?.none,
            footer: EmptyView?.none,
        )
    }
}
