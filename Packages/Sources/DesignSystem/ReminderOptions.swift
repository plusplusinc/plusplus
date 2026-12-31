import SwiftUI

/// What Settings' Reminders row opens to, under the switch in its header: how long before a workout
/// its reminder comes, on the − and + keys and the ruler a `ValueRow` has, under a picture of the
/// next to come (`ReminderPicture`) while there is one, its time moving with the ruler; dimmed in
/// place while they are off (`dimmedWhileOff(_:)`). With notifications off for the app in iOS
/// Settings (`isRefused`), a line that says so and a green button that goes there instead
/// (`SettingProblem`), as no choice made here would bring one.
public struct ReminderOptions: View {
    private let next: ReminderPicture?
    private let isOn: Bool
    private let isOpen: Bool
    private let minutes: Int
    private let ruler: ValueRuler
    private let canDecrease: Bool
    private let canIncrease: Bool
    private let onStep: (StepKey) -> Void
    private let isRefused: Bool
    private let openSettings: () -> Void

    @State private var rulerSteps = RulerSteps()

    /// `isOpen` is whether the row is; `ruler` sets `minutes`.
    public init(
        next: ReminderPicture?,
        isOn: Bool,
        isOpen: Bool,
        minutes: Int,
        ruler: ValueRuler,
        canDecrease: Bool,
        canIncrease: Bool,
        onStep: @escaping (StepKey) -> Void,
        isRefused: Bool,
        openSettings: @escaping () -> Void,
    ) {
        self.next = next
        self.isOn = isOn
        self.isOpen = isOpen
        self.minutes = minutes
        self.ruler = ruler
        self.canDecrease = canDecrease
        self.canIncrease = canIncrease
        self.onStep = onStep
        self.isRefused = isRefused
        self.openSettings = openSettings
    }

    public var body: some View {
        VStack(spacing: 0) {
            if isRefused {
                SettingProblem(
                    "Notifications are off for PlusPlus.",
                    button: "Enable in Settings",
                    opens: "Settings",
                    action: openSettings,
                )
                .transition(.opacity)
            } else {
                VStack(spacing: 0) {
                    VStack(spacing: Spacing.sm) {
                        next.transition(.opacity)
                            .dimmedWhileOff(!isOn)
                        // Disabled alone: a key dims itself, and under both it all but went.
                        StepKeys(canDecrease: canDecrease, canIncrease: canIncrease, onStep: step)
                            .disabled(!isOn)
                    }
                    .padding(.horizontal, ValueRowFill.controlInset)
                    .padding(.bottom, ValueRowFill.inset)
                    ruler.shown(isOpen).steps(rulerSteps)
                        .dimmedWhileOff(!isOn)
                        .padding(.bottom, ValueRowFill.inset)
                }
                .transition(.opacity)
            }
        }
        .sensoryFeedback(.picked, trigger: minutes)
    }

    private func step(_ key: StepKey) {
        rulerSteps.count += 1
        withAnimation(.quickChange) {
            onStep(key)
        }
    }
}

/// A reminder as it will arrive: the app's icon, its title, its workout's name, and at the
/// trailing edge the day and time it comes. The name goes onto a second line before it is cut, as
/// in the system's own. At the accessibility sizes the day and time go under the name. VoiceOver
/// reads it as one.
public struct ReminderPicture: View {
    private let title: String
    private let name: String
    private let time: String
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @ScaledMetric(relativeTo: .subheadline) private var iconSize: CGFloat = 36

    public init(title: String, name: String, time: String) {
        self.title = title
        self.name = name
        self.time = time
    }

    public var body: some View {
        HStack(spacing: Spacing.sm) {
            icon
            VStack(alignment: .leading, spacing: 0) {
                HStack(alignment: .firstTextBaseline, spacing: Spacing.sm) {
                    Text(AttributedString.monoNumbers(
                        title,
                        font: .ppRowDetailNumber.weight(.semibold),
                    ))
                    .font(.ppRowDetail.weight(.semibold))
                    if !dynamicTypeSize.isAccessibilitySize {
                        Spacer(minLength: 0)
                        timeText
                            .layoutPriority(1)
                    }
                }
                Text(name)
                    .font(.ppRowDetail)
                    .lineLimit(2)
                if dynamicTypeSize.isAccessibilitySize {
                    timeText
                }
            }
            .foregroundStyle(.pp(.textPrimary))
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(Spacing.sm + Spacing.xxs)
        .background(Color.pp(.background), in: .rect(cornerRadius: Radius.key))
        .accessibilityElement(children: .combine)
    }

    private var timeText: some View {
        Text(AttributedString.monoNumbers(time, font: .ppCaptionNumber))
            .font(.ppCaption)
            .foregroundStyle(.pp(.textSecondary))
            .contentTransition(reduceMotion ? .opacity : .numericText())
    }

    private var icon: some View {
        Text(verbatim: "++")
            .font(.ppRowDetailNumber.weight(.bold))
            .foregroundStyle(.pp(.accent))
            .frame(width: iconSize, height: iconSize)
            .background(Color.pp(.well), in: .rect(cornerRadius: Radius.sm))
            .accessibilityHidden(true)
    }
}

#Preview {
    @Previewable @State var lead = 10
    @Previewable @State var isOn = true
    VStack(spacing: Spacing.sm) {
        ForEach([false, true], id: \.self) { isRefused in
            SettingRow(
                "Reminders",
                value: isOn && !isRefused ? "\(lead) min before" : "Off",
                dial: isRefused ? nil : ("\(lead) min before", Double(lead)),
                isOff: !isOn || isRefused,
                isOn: isRefused ? nil : $isOn.animation(.tapChange),
                isOpen: true,
            ) { } content: {
                ReminderOptions(
                    next: ReminderPicture(
                        title: "Workout at 6:59 AM",
                        name: "Upper body push with the long warm-up, then accessories",
                        time: "Thu 6:\(59 - lead) AM",
                    ),
                    isOn: isOn,
                    isOpen: true,
                    minutes: lead,
                    ruler: ValueRuler(
                        value: Double(lead),
                        range: 1 ... 49,
                        tick: 1,
                        medium: 5,
                        major: 10,
                    ) { lead = Int($0) },
                    canDecrease: lead > 1,
                    canIncrease: lead < 49,
                    onStep: { lead += $0 == .increase ? 1 : -1 },
                    isRefused: isRefused,
                    openSettings: { },
                )
            }
        }
    }
    .padding(Spacing.md)
    .frame(maxHeight: .infinity)
    .sheetGround()
}
