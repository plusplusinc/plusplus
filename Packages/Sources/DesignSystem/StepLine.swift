import SwiftUI

/// A set's name and its number between its keys, in a `SetStepLines`; Constant, the keys alone,
/// grown over both. Variable, VoiceOver reads it as one element, "Set 2, 10 reps", selected while
/// it is the one picked, and steps it with a swipe up or down; Constant, as the two keys. Equal
/// while what it shows is, so a ruler moving one line's number leaves the others undrawn.
struct StepLine: View, Equatable {
    let line: SetSteps.Line
    let isVariable: Bool
    let isPicked: Bool
    let columns: StepLineLayout.Columns
    let onPick: () -> Void
    let onStep: (StepKey) -> Void

    static func == (one: Self, other: Self) -> Bool {
        one.line.showsSame(as: other.line)
            && one.isVariable == other.isVariable && one.isPicked == other.isPicked
            && one.columns == other.columns
    }

    var body: some View {
        StepLineLayout(
            spread: isVariable ? 1 : 0,
            columns: columns,
            // In line with the row's label.
            nameInset: ValueRowFill.inset - ValueRowFill.controlInset - SetStepLines.cardInset,
        ) {
            // Under the keys, which slide off them.
            Text(AttributedString.monoNumbers(line.name, font: .ppRowTitleNumber))
                .font(.ppRowTitle)
                .foregroundStyle(.pp(isVariable && isPicked ? .textPrimary : .textSecondary))
                .lineLimit(1)
                .minimumScaleFactor(SetSteps.shrink)
                .animation(keyedFade) { $0.opacity(isVariable ? 1 : 0) }
                // Placed on the line's own motion, not the fade's, which ran ahead of its row.
                .geometryGroup()
                .accessibilityShown(isVariable)
            ValueText(text: line.value, number: line.number)
                .lineLimit(1)
                .minimumScaleFactor(SetSteps.shrink)
                .animation(keyedFade) { $0.opacity(isVariable ? 1 : 0) }
                .geometryGroup()
                .accessibilityShown(isVariable)
            key(.decrease)
                .disabled(!line.canDecrease)
            key(.increase)
                .disabled(!line.canIncrease)
        }
        .accessibilityElement(children: isVariable ? .ignore : .contain)
        .accessibilityLabel(isVariable ? line.name : "")
        .accessibilityValue(isVariable ? line.spokenValue : "")
        .accessibilityAddTraits(isVariable && isPicked ? .isSelected : [])
        // Without its own, a double tap goes to the line's middle, which can be on its − key.
        .accessibilityAction { onPick() }
        .accessibilityAdjustableAction { direction in
            switch direction {
            case .increment: onStep(.increase)
            case .decrement: onStep(.decrease)
            @unknown default: break
            }
        }
    }

    /// The name and the number go before the keys close over them, and come once they have
    /// opened.
    private var keyedFade: Animation {
        isVariable ? .fade.delay(Motion.quickChange) : .keyStrike
    }

    private func key(_ key: StepKey) -> some View {
        StepKeyButton(
            key: key,
            height: isVariable ? SetStepLines.keyHeight : ValueRowFill.keyHeight,
            cornerRadius: isVariable ? Radius.key - SetStepLines.cardInset : Radius.key,
        ) { onStep(key) }
    }
}

/// The − and + under a row's value, where one pair stands alone. A key that can't step is
/// disabled.
struct StepKeys: View {
    let canDecrease: Bool
    let canIncrease: Bool
    let onStep: (StepKey) -> Void

    var body: some View {
        HStack(spacing: Spacing.sm) {
            key(.decrease)
                .disabled(!canDecrease)
            key(.increase)
                .disabled(!canIncrease)
        }
    }

    private func key(_ key: StepKey) -> some View {
        StepKeyButton(
            key: key,
            height: ValueRowFill.keyHeight,
            cornerRadius: Radius.key,
        ) { onStep(key) }
    }
}

/// A − or + key in a `ValueRow`: the whole key is the button, not just its glyph, and it repeats
/// while held.
struct StepKeyButton: View {
    let key: StepKey
    let height: CGFloat
    let cornerRadius: CGFloat
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Label(
                key == .increase ? "Increase" : "Decrease",
                systemImage: key == .increase ? "plus" : "minus",
            )
            .labelStyle(.iconOnly)
            .font(.ppButton)
            .foregroundStyle(.pp(.textPrimary))
            .frame(maxWidth: .infinity, minHeight: height)
            .background(Color.pp(.background), in: .rect(cornerRadius: cornerRadius))
            .contentShape(.rect(cornerRadius: cornerRadius))
        }
        .buttonStyle(.plain)
        .buttonRepeatBehavior(.enabled)
    }
}
