#if os(iOS)
import SwiftUI

/// When workouts start: the choice, None, Constant, or Variable, and under it the clock's wheel.
/// Where each day has its own time, a tile for each training day sits between them, its short name
/// and its time, the one the wheel sets filled. With no time the card is the choice alone. The
/// tiles share one line, their times shrinking alike to fit, and three to a line at the
/// accessibility sizes. VoiceOver reads a tile as its day and time, selected while picked.
public struct TimeCard<Choice: Hashable>: View {
    /// A training day's tile.
    public struct Day: Identifiable {
        /// The Calendar weekday number, 1 (Sunday) to 7.
        public let id: Int
        let short: String
        let name: String
        let time: ClockTime

        public init(id: Int, short: String, name: String, time: ClockTime) {
            self.id = id
            self.short = short
            self.name = name
            self.time = time
        }
    }

    private let choices: [(value: Choice, title: String)]
    private let selection: Binding<Choice>
    private let days: [Day]
    private let picked: Binding<Int?>
    private let wheel: ClockWheel?
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    /// `days` is empty where one time is for them all, and `wheel` nil where there is none.
    /// `picked` is the day `wheel` sets.
    public init(
        choices: [(value: Choice, title: String)],
        selection: Binding<Choice>,
        days: [Day],
        picked: Binding<Int?>,
        wheel: ClockWheel?,
    ) {
        self.choices = choices
        self.selection = selection
        self.days = days
        self.picked = picked
        self.wheel = wheel
    }

    public var body: some View {
        VStack(spacing: 0) {
            StackingChoice(label: "Time", choices: choices, selection: selection)
                .padding(ValueRowFill.controlInset)
            if !days.isEmpty {
                tiles
                    .padding(.horizontal, ValueRowFill.controlInset)
                    .padding(.top, Spacing.xs)
                    .transition(.opacity)
            }
            if let wheel {
                // A wheel for each time set: one still turning lands on its own.
                ZStack {
                    wheel
                        .id(picked.wrappedValue)
                        .transition(.opacity)
                }
                .padding(.vertical, Spacing.sm)
                .transition(.opacity)
            }
        }
        .frame(maxWidth: .infinity)
        .valueRowFill()
        // One trigger: a choice into or out of days changes the picked one with it.
        .sensoryFeedback(
            .picked,
            trigger: Picks(choice: selection.wrappedValue, day: picked.wrappedValue),
        )
    }

    private struct Picks: Equatable {
        let choice: Choice
        let day: Int?
    }

    @ViewBuilder private var tiles: some View {
        if dynamicTypeSize.isAccessibilitySize {
            let column = GridItem(.flexible(), spacing: Spacing.xs)
            LazyVGrid(columns: [column, column, column], spacing: Spacing.xs) {
                ForEach(days, content: tile)
            }
        } else {
            HStack(spacing: Spacing.xs) {
                ForEach(days, content: tile)
            }
        }
    }

    private func tile(_ day: Day) -> some View {
        let isPicked = day.id == picked.wrappedValue
        return Button { picked.wrappedValue = day.id } label: {
            VStack(spacing: Spacing.xs) {
                Text(day.short)
                    .font(.ppButton)
                    .foregroundStyle(.pp(isPicked ? .background : .textPrimary))
                    .lineLimit(1)
                    .minimumScaleFactor(0.5)
                ClockText(
                    time: day.time,
                    color: isPicked ? .background : .textSecondary,
                    periodColor: isPicked ? .background : .textSecondary,
                )
            }
            .padding(.horizontal, Spacing.xxs)
            .padding(.vertical, Spacing.sm)
            .frame(maxWidth: .infinity, minHeight: Touch.minimum)
            .background(
                Color.pp(isPicked ? .textPrimary : .background),
                in: .rect(cornerRadius: Radius.key),
            )
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(day.name)
        .accessibilityValue(day.time.whole)
        .accessibilityAddTraits(isPicked ? .isSelected : [])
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
    @Previewable @State var choice = "Variable"
    @Previewable @State var picked: Int? = 3
    @Previewable @State var lead = 10
    let evening = ClockTime(minutes: 1080, locale: .current)
    ScrollView {
        VStack(spacing: Spacing.sm) {
            TimeCard(
                choices: ["None", "Constant", "Variable"].map { ($0, $0) },
                selection: $choice.animation(.tapChange),
                days: choice == "Variable" ? [
                    .init(id: 2, short: "Mon", name: "Monday", time: evening),
                    .init(id: 3, short: "Tue", name: "Tuesday", time: evening),
                ] : [],
                picked: $picked.animation(.tapChange),
                wheel: choice == "None" ? nil : ClockWheel(
                    label: "Tuesday",
                    minutes: 1080,
                    step: 5,
                    locale: .current,
                ) { _ in },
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
#endif
