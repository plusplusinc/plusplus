import SwiftUI

/// A set's name and its number between its keys, in a `SetStepLines`; Constant, the keys alone,
/// grown over both. Variable, VoiceOver reads it as one element, "Set 2, 10 reps", selected while
/// it is the one picked, and steps it with a swipe up or down; Constant, as the two keys. Equal
/// while what it shows is, so a ruler moving one line's number leaves the others undrawn.
///
/// Of a set with a number for each side, one of them, its letter by its keys, "Set 2, left"; the
/// first has the set's name, beside both. Where the sides can go from one number to two, the name
/// is their menu, two small arrows after it, faint until the set is picked, and VoiceOver has the
/// menu's other choice among the element's actions.
struct StepLine: View, Equatable {
    let line: SetSteps.Line
    /// Its number's place in `line`.
    let index: Int
    let isVariable: Bool
    /// Whether its set is picked.
    let isPicked: Bool
    /// Whether its own number is the one of them picked.
    let isNumberPicked: Bool
    let columns: StepLineLayout.Columns
    let onPick: () -> Void
    let onStep: (StepKey) -> Void
    let onSplit: (Bool) -> Void

    static func == (one: Self, other: Self) -> Bool {
        one.number.showsSame(as: other.number)
            && one.line.id == other.line.id && one.line.name == other.line.name
            && one.line.canSplit == other.line.canSplit
            && one.line.numbers.count == other.line.numbers.count && one.index == other.index
            && one.isVariable == other.isVariable && one.isPicked == other.isPicked
            && one.isNumberPicked == other.isNumberPicked && one.columns == other.columns
    }

    private var number: SetSteps.Number {
        line.numbers[index]
    }

    private var isSplit: Bool {
        line.numbers.count > 1
    }

    private var spokenName: String {
        [line.name, number.side?.name].compactMap(\.self).joined(separator: ", ")
    }

    var body: some View {
        StepLineLayout(
            spread: isVariable ? 1 : 0,
            columns: columns,
            // In line with the row's label.
            nameInset: ValueRowFill.inset - ValueRowFill.controlInset - SetStepLines.cardInset,
            hasName: index == 0,
            nameDrop: isSplit ? SetStepLines.keyHeight + Spacing.sm : 0,
        ) {
            // Under the keys, which slide off them.
            Group {
                if index > 0 {
                    Color.clear.frame(width: 0, height: 0)
                } else if line.canSplit {
                    SetNameMenu(
                        name: line.name,
                        isPicked: isVariable && isPicked,
                        isSplit: isSplit,
                        onOpen: onPick,
                        onSplit: onSplit,
                    )
                    .allowsHitTesting(isVariable)
                } else {
                    name
                }
            }
            .animation(keyedFade) { $0.opacity(isVariable ? 1 : 0) }
            // Placed on the line's own motion, not the fade's, which ran ahead of its row.
            .geometryGroup()
            .accessibilityShown(isVariable)
            Group {
                if let value = number.value {
                    ValueText(text: value, number: number.number)
                } else {
                    Text(verbatim: "–")
                        .font(.ppRowTitleNumber)
                        .foregroundStyle(.pp(.textSecondary))
                }
            }
            .lineLimit(1)
            .minimumScaleFactor(SetSteps.shrink)
            .animation(keyedFade) { $0.opacity(isVariable ? 1 : 0) }
            .geometryGroup()
            .accessibilityShown(isVariable)
            // A tap on it picks its side, by the line's room behind it (`SetStepLines`).
            .allowsHitTesting(false)
            key(.decrease)
                .disabled(!number.canDecrease)
            key(.increase)
                .disabled(!number.canIncrease)
            if let side = number.side {
                Text(side.letter)
                    .font(.ppRowDetail)
                    .foregroundStyle(.pp(isNumberPicked ? .textPrimary : .textSecondary))
                    .lineLimit(1)
                    .animation(keyedFade) { $0.opacity(isVariable ? 1 : 0) }
                    .geometryGroup()
                    .allowsHitTesting(false)
                    .transition(.opacity)
            }
        }
        .accessibilityElement(children: isVariable ? .ignore : .contain)
        .accessibilityLabel(isVariable ? spokenName : "")
        .accessibilityValue(isVariable ? number.spokenValue : "")
        .accessibilityAddTraits(isVariable && isNumberPicked ? .isSelected : [])
        // Without its own, a double tap goes to the line's middle, which can be on its − key.
        .accessibilityAction { onPick() }
        .accessibilityActions {
            if isVariable, line.canSplit {
                Button(SetNameMenu.title(isSplit: !isSplit)) { onSplit(!isSplit) }
            }
        }
        .modifier(Adjusts(isOn: number.value != nil, onStep: onStep))
        // VoiceOver's frame is the line's own, where the name reaches down beside the second.
        .contentShape(.accessibility, .rect)
    }

    private var name: some View {
        SetName(name: line.name, isPicked: isVariable && isPicked)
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
            // Nothing to step where nothing was logged; their room stays.
            .opacity(number.value == nil ? 0 : 1)
    }
}

/// VoiceOver's swipe up or down, for a line with a number to step.
private struct Adjusts: ViewModifier {
    let isOn: Bool
    let onStep: (StepKey) -> Void

    func body(content: Content) -> some View {
        if isOn {
            content.accessibilityAdjustableAction { direction in
                switch direction {
                case .increment: onStep(.increase)
                case .decrement: onStep(.decrease)
                @unknown default: break
                }
            }
        } else {
            content
        }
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
