import SwiftUI

/// One of a few options on a card, exactly one chosen, as Routine's Loop and Shuffle. Top to
/// bottom: its name at a workout's size, with the app's choice mark at its trailing edge,
/// `SettingRow`'s: a green `checkmark.circle.fill` while chosen, a gray `circle` not, at a row
/// title's size, the two crossfading; under the name, a gray line on what it does, wrapping as it
/// needs; then, given one, its preview of the days ahead (`WeekPreviewList`), at full strength
/// whether chosen or not, so only the mark says which is. The row takes the height its content
/// needs. A line under it, as the app's lists draw it, but under the card's last. A tap chooses
/// it, a selection tick as it becomes chosen. VoiceOver reads it as one button, selected while
/// chosen: its name, then its line and each day of its preview (`WeekPreview.spoken`).
public struct OptionRow: View {
    private let title: String
    private let detail: String
    private let preview: WeekPreview?
    private let isChosen: Bool
    private let isLast: Bool
    private let choose: () -> Void

    public init(
        _ title: String,
        detail: String,
        preview: WeekPreview? = nil,
        isChosen: Bool,
        isLast: Bool = false,
        choose: @escaping () -> Void,
    ) {
        self.title = title
        self.detail = detail
        self.preview = preview
        self.isChosen = isChosen
        self.isLast = isLast
        self.choose = choose
    }

    public var body: some View {
        Button(action: choose) {
            VStack(alignment: .leading, spacing: Spacing.sm) {
                HStack(alignment: .center, spacing: Spacing.md) {
                    VStack(alignment: .leading, spacing: Spacing.xxs) {
                        Text(title)
                            .font(.ppWorkoutName)
                            .foregroundStyle(.pp(.textPrimary))
                        Text(detail)
                            .font(.ppRowDetail)
                            .foregroundStyle(.pp(.textSecondary))
                            .fixedSize(horizontal: false, vertical: true)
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
                preview.map(WeekPreviewList.init)
            }
            .padding(.vertical, Spacing.md)
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(title)
        .accessibilityValue(preview.map { "\(detail). \($0.spoken)" } ?? detail)
        .accessibilityAddTraits(isChosen ? .isSelected : [])
        .overlay(alignment: .bottom) { RowLine().opacity(isLast ? 0 : 1) }
        .sensoryFeedback(.selection, trigger: isChosen) { _, chosen in chosen }
    }
}

/// What an option puts on the days ahead, one a line, as Routine previews today and the six
/// days after: each day's weekday, short, and the workout on it. Today's, when it is one, is
/// green with its workout bright; no "today" word shows.
public struct WeekPreview: Equatable, Sendable {
    public struct Day: Equatable, Sendable {
        /// "Tue".
        public let weekday: String
        /// "Tuesday", as VoiceOver hears it.
        public let spokenWeekday: String
        public let workout: String
        public let isToday: Bool

        public init(weekday: String, spokenWeekday: String, workout: String, isToday: Bool) {
            self.weekday = weekday
            self.spokenWeekday = spokenWeekday
            self.workout = workout
            self.isToday = isToday
        }
    }

    public let days: [Day]

    public init(_ days: [Day]) {
        self.days = days
    }

    /// What VoiceOver hears, each day in full: "Today, Tuesday, Push. Wednesday, Pull."
    public var spoken: String {
        days.map { day in
            let words = "\(day.spokenWeekday), \(day.workout)."
            return day.isToday ? "Today, \(words)" : words
        }
        .joined(separator: " ")
    }
}

/// `WeekPreview` drawn: the weekdays in SF Mono, in a column as wide as the widest shown, and
/// each workout's name on its line after it, cut at its tail only where it can't fit; at the
/// accessibility sizes each name wraps under its day. The last lines fade toward the card
/// (`ContinuingFade`), so the list reads as going on past the week.
struct WeekPreviewList: View {
    let preview: WeekPreview
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    var body: some View {
        Group {
            if dynamicTypeSize.isAccessibilitySize {
                VStack(alignment: .leading, spacing: Spacing.xs) {
                    ForEach(preview.days.indices, id: \.self) { index in
                        VStack(alignment: .leading, spacing: 0) {
                            weekday(preview.days[index])
                            workout(preview.days[index])
                                .fixedSize(horizontal: false, vertical: true)
                        }
                    }
                }
            } else {
                Grid(
                    alignment: .leadingFirstTextBaseline,
                    horizontalSpacing: Spacing.sm,
                    verticalSpacing: Spacing.xs,
                ) {
                    ForEach(preview.days.indices, id: \.self) { index in
                        GridRow {
                            weekday(preview.days[index])
                            workout(preview.days[index])
                                .lineLimit(1)
                                .truncationMode(.tail)
                                .frame(maxWidth: .infinity, alignment: .leading)
                        }
                    }
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .modifier(ContinuingFade())
    }

    private func weekday(_ day: WeekPreview.Day) -> some View {
        Text(day.weekday)
            .font(.ppRowDetailNumber)
            .foregroundStyle(.pp(day.isToday ? .accent : .textSecondary))
    }

    private func workout(_ day: WeekPreview.Day) -> some View {
        Text(day.workout)
            .font(.ppRowDetail)
            .foregroundStyle(.pp(day.isToday ? .textPrimary : .textSecondary))
    }
}

/// The days go on past a preview's last line: its last line or two fade toward whatever is
/// behind, by a mask, so it holds in dark, light, and Void. One piece, to swap for a closing
/// line of dots or a phrase. A short list fades over at most its lower part, never all of it.
struct ContinuingFade: ViewModifier {
    /// About two lines of the preview's text.
    @ScaledMetric(relativeTo: .subheadline) private var reach = 40.0
    /// How much of the last line still shows at the bottom.
    private static let endOpacity = 0.15

    func body(content: Content) -> some View {
        content.mask {
            GeometryReader { geometry in
                VStack(spacing: 0) {
                    Color.black
                    LinearGradient(
                        colors: [.black, .black.opacity(Self.endOpacity)],
                        startPoint: .top,
                        endPoint: .bottom,
                    )
                    .frame(height: min(reach, geometry.size.height * 0.5))
                }
            }
        }
    }
}

#Preview {
    let names = [
        "Don\u{2019}t feel like an old man yet",
        "Throwing my kids up in the air",
        "Foundation builder",
    ]
    let days = ["Tue", "Wed", "Thu", "Fri", "Mon"]
    let preview = WeekPreview(days.indices.map { index in
        .init(
            weekday: days[index],
            spokenWeekday: days[index],
            workout: names[index % names.count],
            isToday: index == 0,
        )
    })
    VStack(spacing: 0) {
        OptionRow(
            "Loop",
            detail: "Repeats the workouts in order",
            preview: preview,
            isChosen: true,
        ) { }
        OptionRow(
            "Shuffle",
            detail: "Picks the next workout automatically",
            preview: preview,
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
