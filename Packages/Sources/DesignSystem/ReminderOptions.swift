import SwiftUI

/// What Settings' Reminders row opens to: how long before a workout its reminder comes, one of
/// `choices`, under a picture of the next to come (`ReminderPicture`) while there is one. With
/// notifications off for the app in iOS Settings (`isRefused`), a line that says so and a green
/// button that goes there instead (`SettingProblem`), as no choice made here would bring one.
public struct ReminderOptions<Lead: Hashable>: View {
    private let next: ReminderPicture?
    private let choices: [(value: Lead, title: String)]
    @Binding private var selection: Lead
    private let isRefused: Bool
    private let openSettings: () -> Void

    public init(
        next: ReminderPicture?,
        choices: [(value: Lead, title: String)],
        selection: Binding<Lead>,
        isRefused: Bool,
        openSettings: @escaping () -> Void,
    ) {
        self.next = next
        self.choices = choices
        _selection = selection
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
                VStack(spacing: Spacing.sm) {
                    next.transition(.opacity)
                    StackingChoice(label: "Reminders", choices: choices, selection: $selection)
                        // The picture coming and going moves it as one: ungrouped, the two words
                        // whose colors change went ahead of their track.
                        .geometryGroup()
                }
                .padding([.horizontal, .bottom], ValueRowFill.controlInset)
                .transition(.opacity)
            }
        }
        .sensoryFeedback(.picked, trigger: selection)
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
    VStack(spacing: Spacing.sm) {
        ForEach([false, true], id: \.self) { isRefused in
            SettingRow("Reminders", value: "\(lead) min before", isOpen: true) { } content: {
                ReminderOptions(
                    next: lead == 0 ? nil : ReminderPicture(
                        title: "Workout at 6:00 AM",
                        name: "Upper body push with the long warm-up, then accessories",
                        time: "Thu 5:\(60 - lead) AM",
                    ),
                    choices: [(0, "Off"), (5, "5 min before"), (10, "10 min before")],
                    selection: $lead.animation(.tapChange),
                    isRefused: isRefused,
                ) { }
            }
        }
    }
    .padding(Spacing.md)
    .frame(maxHeight: .infinity)
    .sheetGround()
}
