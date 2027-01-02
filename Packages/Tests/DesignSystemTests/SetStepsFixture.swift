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
    /// The right side's value of each set with one for each side, by its place; nil inside for a
    /// side never logged. With none, no set has sides.
    var rights: [Int: String?] = [:]
    var isDone = false
    var onSplit: (Int, Bool) -> Void = { _, _ in }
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
                SetSteps.Line(
                    id: index + 1,
                    name: "\(word) \(index + 1)",
                    numbers: numbers(index, value),
                    canSplit: !rights.isEmpty && rights[index] != .some(nil),
                )
            },
            onStep: { set, _, key in onStep(set, key) },
            onSplit: rights.isEmpty ? nil : onSplit,
        )
    }

    private func numbers(_ index: Int, _ value: String) -> [SetSteps.Number] {
        guard let right = rights[index] else { return [number(value)] }
        let side = SetSteps.Number.Side(letter: "R", name: "right")
        return [
            number(value, side: .init(letter: "L", name: "left")),
            right.map { number($0, side: side) } ?? .init(notLogged: side),
        ]
    }

    private func number(_ value: String, side: SetSteps.Number.Side? = nil) -> SetSteps.Number {
        let number = Double(value) ?? 0
        return .init(
            side: side,
            value: value,
            number: number,
            spokenValue: "\(value) \(unit)",
            canDecrease: true,
            canIncrease: true,
            ruler: hasRuler ? ValueRuler(value: number, range: 0 ... 1000) { _ in } : nil,
        )
    }

    /// The lines alone, on a row's fill, with `picked` on the card.
    func lines(picked: Int) -> some View {
        SetStepLines(steps: steps, isOpen: true, picked: picked)
            .padding(Spacing.sm)
            .valueRowFill()
    }

    /// The whole row, reading `value`.
    func row(_ value: RowValue, isOpen: Bool = true) -> some View {
        ValueRow(
            label: label,
            value: value,
            number: Double(values[0]) ?? 0,
            spokenValue: value.text,
            isOpen: isOpen,
            isDone: isDone,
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
