import SwiftUI

/// How the times' sheet sets them: none, one for every training day, or one for each.
public enum TimeChoice: CaseIterable, Sendable {
    case none
    case constant
    case variable

    var title: String {
        switch self {
        case .none: "None"
        case .constant: "Constant"
        case .variable: "Variable"
        }
    }
}

/// When workouts start, set as the exercise's sheet sets a number its sets can each have
/// (`SetSteps`): None, Constant, or Variable, and under it, Constant, one pair of − and + keys and
/// their ruler, the time beside the title; Variable, a line for each training day with its own,
/// the ruler under the one picked. With None the keys and ruler close. VoiceOver reads the title
/// and its time as one element, which a swipe up or down steps.
public struct TimesCard: View {
    private let choice: Binding<TimeChoice>
    private let steps: SetSteps
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    /// `lines` are the training days', all at the one time while Constant, when there is always
    /// one. `onStep` gets the line's id and its key.
    public init(
        choice: Binding<TimeChoice>,
        lines: [SetSteps.Line],
        onStep: @escaping (SetSteps.Line.ID, StepKey) -> Void,
    ) {
        self.choice = choice
        let isVariable = choice.wrappedValue == .variable
        steps = SetSteps(
            label: "Time",
            isTime: true,
            isVariable: Binding { isVariable } set: { choice.wrappedValue = $0 ? .variable
                : .constant
            },
            lines: lines,
            onStep: onStep,
        )
    }

    public var body: some View {
        let isOpen = choice.wrappedValue != .none
        VStack(alignment: .leading, spacing: 0) {
            header
            StackingChoice(
                label: "Time",
                choices: TimeChoice.allCases.map { ($0, $0.title) },
                selection: choice,
            )
            .padding([.horizontal, .bottom], ValueRowFill.controlInset)
            SetStepLines(steps: steps, isOpen: isOpen)
                .padding([.horizontal, .bottom], ValueRowFill.controlInset)
                // At its own height even while closed, as a value row's stepper is.
                .fixedSize(horizontal: false, vertical: true)
                .opacity(isOpen ? 1 : 0)
                .allowsHitTesting(isOpen)
                .accessibilityShown(isOpen)
                .frame(height: isOpen ? nil : 0, alignment: .top)
                .clipped()
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .valueRowFill()
        .sensoryFeedback(.picked, trigger: steps.lines.map(\.number))
        .sensoryFeedback(.picked, trigger: choice.wrappedValue)
    }

    private var header: some View {
        let isStacked = dynamicTypeSize.isAccessibilitySize
        let layout = isStacked
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: Spacing.sm))
            : AnyLayout(HStackLayout(spacing: Spacing.sm))
        let title = choice.wrappedValue == .variable ? "Each training day" : "Every training day"
        let line = choice.wrappedValue == .constant ? steps.lines.first : nil
        return layout {
            Text(title)
                .font(.ppRowTitle)
                .foregroundStyle(.pp(.textPrimary))
                .contentTransition(.opacity)
                .frame(maxWidth: .infinity, alignment: .leading)
            if let line {
                ValueText(text: line.value, number: line.number)
                    .transition(.opacity)
            }
        }
        .padding(ValueRowFill.inset)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(title)
        .modifier(StepsByVoice(line: line, onStep: steps.onStep))
    }
}

/// The one time read with the title and stepped by a swipe; nothing to step without one.
private struct StepsByVoice: ViewModifier {
    let line: SetSteps.Line?
    let onStep: (SetSteps.Line.ID, StepKey) -> Void

    func body(content: Content) -> some View {
        if let line {
            content
                .accessibilityValue(line.spokenValue)
                .accessibilityAdjustableAction { direction in
                    switch direction {
                    case .increment where line.canIncrease: onStep(line.id, .increase)
                    case .decrement where line.canDecrease: onStep(line.id, .decrease)
                    default: break
                    }
                }
        } else {
            content.accessibilityAddTraits(.isHeader)
        }
    }
}

/// How long before a workout its reminder comes, one of `choices`. With notifications off for the
/// app in iOS Settings (`isRefused`), it says so under them, with a green button that goes there.
public struct ReminderCard<Lead: Hashable>: View {
    private let choices: [(value: Lead, title: String)]
    private let selection: Binding<Lead>
    private let isRefused: Bool
    private let openSettings: () -> Void

    public init(
        choices: [(value: Lead, title: String)],
        selection: Binding<Lead>,
        isRefused: Bool,
        openSettings: @escaping () -> Void,
    ) {
        self.choices = choices
        self.selection = selection
        self.isRefused = isRefused
        self.openSettings = openSettings
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text("Reminder")
                .font(.ppRowTitle)
                .foregroundStyle(.pp(.textPrimary))
                .accessibilityAddTraits(.isHeader)
                .padding(ValueRowFill.inset)
            StackingChoice(label: "Reminder", choices: choices, selection: selection)
                .padding([.horizontal, .bottom], ValueRowFill.controlInset)
            if isRefused {
                VStack(alignment: .leading, spacing: Spacing.sm) {
                    Text("Notifications are off for PlusPlus.")
                        .font(.ppRowDetail)
                        .foregroundStyle(.pp(.textSecondary))
                        .fixedSize(horizontal: false, vertical: true)
                    Button(action: openSettings) {
                        HStack(spacing: Spacing.sm) {
                            Text("Enable in Settings")
                            Image(systemName: "arrow.up.forward")
                                .imageScale(.small)
                                .fontWeight(.semibold)
                                .accessibilityHidden(true)
                        }
                    }
                    .buttonStyle(.greenPill())
                    .accessibilityHint("Opens Settings")
                }
                .padding(.horizontal, ValueRowFill.inset)
                .padding(.top, Spacing.sm)
                .padding(.bottom, ValueRowFill.inset)
                .transition(.opacity)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .valueRowFill()
        .sensoryFeedback(.picked, trigger: selection.wrappedValue)
    }
}

/// A `SegmentedChoice` of words, one over another at the accessibility sizes, leading, where
/// three side by side can't be read.
private struct StackingChoice<Value: Hashable>: View {
    let label: String
    let choices: [(value: Value, title: String)]
    @Binding var selection: Value
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    var body: some View {
        let isStacked = dynamicTypeSize.isAccessibilitySize
        SegmentedChoice(
            label: label,
            values: choices.map(\.value),
            selection: selection,
            isStacked: isStacked,
            pick: { selection = $0 },
            part: { value, isPicked in
                SegmentTitle(
                    title: choices.first { $0.value == value }?.title ?? "",
                    isPicked: isPicked,
                )
                .padding(.horizontal, isStacked ? Spacing.sm : 0)
                .frame(maxWidth: isStacked ? .infinity : nil, alignment: .leading)
            },
        )
    }
}

#Preview {
    @Previewable @State var choice = TimeChoice.variable
    @Previewable @State var times = [1080, 420, 1080]
    @Previewable @State var lead = 10
    ScrollView {
        VStack(spacing: Spacing.sm) {
            TimesCard(
                choice: $choice.animation(.tapChange),
                lines: times.enumerated().map { index, time in
                    .init(
                        id: index + 1,
                        name: ["Mon", "Tue", "Thu"][index],
                        value: "\(time / 60):\(time % 60)",
                        number: Double(time),
                        spokenValue: "",
                        canDecrease: true,
                        canIncrease: true,
                    )
                },
                onStep: { line, key in times[line - 1] += key == .increase ? 5 : -5 },
            )
            ReminderCard(
                choices: [(0, "Off"), (5, "5 min before"), (10, "10 min before")],
                selection: $lead.animation(.tapChange),
                isRefused: lead == 5,
            ) { }
        }
        .padding(Spacing.md)
    }
    .sheetGround()
}
