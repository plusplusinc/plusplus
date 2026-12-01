import SwiftUI

/// One of a few options on a card, exactly one chosen, as Routine's Loop and Shuffle: its name
/// at a workout's size and, under it, a gray detail; at its trailing edge, centered, the app's
/// choice mark, `SettingRow`'s: a green `checkmark.circle.fill` while chosen, a gray `circle`
/// not, at a row title's size, the two crossfading. The detail is the first of `details`, longest
/// first, that fits two lines as the system lays it out, in two lines' room, so both rows keep
/// their height as the detail changes; at the accessibility sizes the first, whole. A line under
/// it, as the app's lists draw it, but under the card's last. A tap chooses it, a selection
/// tick as it becomes chosen. VoiceOver reads it as a button, selected while chosen, its name
/// then `spokenDetail`.
public struct OptionRow: View {
    private let title: String
    private let details: [Text]
    private let spokenDetail: String
    private let isChosen: Bool
    private let isLast: Bool
    private let choose: () -> Void
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    public init(
        _ title: String,
        details: [Text],
        spokenDetail: String = "",
        isChosen: Bool,
        isLast: Bool = false,
        choose: @escaping () -> Void,
    ) {
        self.title = title
        self.details = details
        self.spokenDetail = spokenDetail
        self.isChosen = isChosen
        self.isLast = isLast
        self.choose = choose
    }

    public var body: some View {
        Button(action: choose) {
            HStack(alignment: .center, spacing: Spacing.md) {
                VStack(alignment: .leading, spacing: Spacing.xxs) {
                    Text(title)
                        .font(.ppWorkoutName)
                        .foregroundStyle(.pp(.textPrimary))
                    detail
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                ZStack {
                    Image(systemName: "circle")
                        .foregroundStyle(.pp(.textSecondary))
                        .opacity(isChosen ? 0 : 1)
                    Image(systemName: "checkmark.circle.fill")
                        .foregroundStyle(.pp(.accent))
                        .opacity(isChosen ? 1 : 0)
                }
                .font(.ppRowTitle)
                .animation(.tapChange, value: isChosen)
                .accessibilityHidden(true)
            }
            .padding(.vertical, Spacing.md)
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .overlay(alignment: .bottom) { RowLine().opacity(isLast ? 0 : 1) }
        .sensoryFeedback(.selection, trigger: isChosen) { _, chosen in chosen }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(title)
        .accessibilityValue(spokenDetail)
        .accessibilityAddTraits(isChosen ? [.isButton, .isSelected] : .isButton)
    }

    @ViewBuilder
    private var detail: some View {
        if dynamicTypeSize.isAccessibilitySize {
            line(details.first ?? Text(verbatim: ""))
                .fixedSize(horizontal: false, vertical: true)
        } else {
            Text(verbatim: " \n ")
                .font(.ppRowDetail)
                .frame(maxWidth: .infinity, alignment: .leading)
                .hidden()
                .overlay(alignment: .topLeading) {
                    ViewThatFits(in: .vertical) {
                        ForEach(details.indices, id: \.self) { index in
                            line(details[index]).fixedSize(horizontal: false, vertical: true)
                        }
                    }
                }
        }
    }

    private func line(_ text: Text) -> some View {
        text
            .font(.ppRowDetail)
            .foregroundStyle(.pp(.textSecondary))
    }
}

/// Routine's preview of what comes next: "Pull today, Legs Thursday, Push Friday", the first
/// green while it is up. Its candidates drop entries from the end, never part of a name, for
/// `OptionRow`'s fitting.
public struct QueuePreview: Equatable, Sendable {
    public struct Entry: Equatable, Sendable {
        public let workout: String
        public let day: String

        public init(workout: String, day: String) {
            self.workout = workout
            self.day = day
        }
    }

    public let entries: [Entry]
    /// Whether the first is up now, and green.
    public let isUp: Bool

    public init(_ entries: [Entry], isUp: Bool) {
        self.entries = entries
        self.isUp = isUp
    }

    /// The entries' words, "Pull today", in order.
    public var phrases: [String] {
        entries.map { "\($0.workout) \($0.day)" }
    }

    /// Every entry, then each fewer, down to the first alone: what `OptionRow` fits.
    public var candidates: [Text] {
        let phrases = phrases
        guard let first = phrases.first else { return [] }
        let lead = Text(first).foregroundStyle(.pp(isUp ? .accent : .textSecondary))
        return (1 ... phrases.count).reversed().map { shown in
            let rest = phrases[1 ..< shown].map { ", \($0)" }.joined()
            return Text("\(lead)\(Text(rest))")
        }
    }

    /// What VoiceOver hears: every entry, comma separated.
    public var spoken: String {
        phrases.joined(separator: ", ")
    }
}

#Preview {
    let preview = QueuePreview([
        .init(workout: "Pull", day: "today"),
        .init(workout: "Legs", day: "Thursday"),
        .init(workout: "Push", day: "Friday"),
        .init(workout: "Pull", day: "Saturday"),
    ], isUp: true)
    VStack(spacing: 0) {
        OptionRow(
            "Loop",
            details: preview.candidates,
            spokenDetail: preview.spoken,
            isChosen: true,
        ) { }
        OptionRow(
            "Shuffle",
            details: [Text("A new order each time around")],
            isChosen: false,
            isLast: true,
        ) { }
    }
    .padding(.horizontal, Spacing.md)
    .background(Color.pp(.well), in: .rect(cornerRadius: Radius.card, style: .continuous))
    .padding(Spacing.md)
    .frame(maxHeight: .infinity, alignment: .top)
    .background(Color.pp(.background))
}
