import SwiftUI

/// Routine's Time, in a card of its own between the days and the order: "None" in gray, the time
/// workouts start, or, where each day has its own (`isByDay`), the usual one with the days that
/// differ under it in gray, "Tue 7:00 AM, Sat 9:00 AM", wrapping where they must; a chevron after
/// it. A tap opens the times' sheet. By day the card keeps the room of its second line whether or
/// not a day differs, so nothing under it moves as one is turned on or off. At the accessibility
/// sizes the times go under the label, a day to a line. VoiceOver reads it as one button, the
/// days by their full names.
public struct TimeRow: View {
    /// A day whose time isn't the usual one.
    public struct Day {
        let name: String
        let spokenName: String
        let time: String

        public init(name: String, spokenName: String, time: String) {
            self.name = name
            self.spokenName = spokenName
            self.time = time
        }
    }

    private let time: String?
    private let differing: [Day]
    private let isByDay: Bool
    private let open: () -> Void
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    /// `time` is nil for none.
    public init(
        time: String?,
        differing: [Day] = [],
        isByDay: Bool = false,
        open: @escaping () -> Void,
    ) {
        self.time = time
        self.differing = differing
        self.isByDay = isByDay
        self.open = open
    }

    /// The least it stands, as the row under it does ("Add workout").
    private static let minHeight: CGFloat = 52

    private var isStacked: Bool {
        dynamicTypeSize.isAccessibilitySize
    }

    public var body: some View {
        Card(nil) {
            Button(action: open) {
                HStack(spacing: Spacing.sm) {
                    ZStack {
                        if isByDay, !isStacked {
                            twoLines
                        }
                        labelAndTimes
                    }
                    Image(systemName: "chevron.forward")
                        .font(.ppRowTitle)
                        .imageScale(.small)
                        .foregroundStyle(.pp(.textSecondary))
                }
                .padding(.vertical, Spacing.sm + Spacing.xs)
                .frame(minHeight: Self.minHeight)
                .contentShape(.rect)
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Time")
            .accessibilityValue(spoken)
        }
    }

    /// The room of a time and one line under it.
    private var twoLines: some View {
        VStack(spacing: Spacing.xxs) {
            Text(verbatim: "0").font(.ppWorkoutLengthNumber)
            Text(verbatim: "0").font(.ppRowDetailNumber)
        }
        .hidden()
    }

    private var labelAndTimes: some View {
        let layout = isStacked
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: Spacing.xs))
            : AnyLayout(HStackLayout(alignment: .firstTextBaseline, spacing: Spacing.md))
        return layout {
            Text("Time")
                .font(.ppWorkoutName)
                .foregroundStyle(.pp(.textPrimary))
                .fixedSize()
            VStack(alignment: isStacked ? .leading : .trailing, spacing: Spacing.xxs) {
                Text(AttributedString.monoNumbers(time ?? "None", font: .ppWorkoutLengthNumber))
                    .font(.ppWorkoutLength)
                    .foregroundStyle(.pp(time == nil ? .textSecondary : .textPrimary))
                if !differing.isEmpty {
                    differingDays
                }
            }
            .frame(maxWidth: .infinity, alignment: isStacked ? .leading : .trailing)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var differingDays: some View {
        let days = differing.map { "\($0.name)\u{A0}\($0.time)" }
        // A line a day shrinks a little to stay one: the widest are a hair too wide for it.
        let lines = isStacked ? days : [days.joined(separator: ", ")]
        // Other days are other text, faded over the old in its place, not letters sliding.
        return ZStack(alignment: isStacked ? .topLeading : .topTrailing) {
            VStack(alignment: isStacked ? .leading : .trailing, spacing: 0) {
                ForEach(lines, id: \.self) { line in
                    Text(AttributedString.monoNumbers(line, font: .ppRowDetailNumber))
                }
            }
            .font(.ppRowDetail)
            .foregroundStyle(.pp(.textSecondary))
            .multilineTextAlignment(.trailing)
            .lineLimit(isStacked ? 1 : nil)
            .minimumScaleFactor(isStacked ? 0.7 : 1)
            .id(lines)
            .transition(.opacity)
        }
        .transition(.opacity)
    }

    private var spoken: String {
        ([time ?? "None"] + differing.map { "\($0.spokenName) \($0.time)" })
            .joined(separator: ", ")
    }
}

#Preview {
    VStack(spacing: Spacing.lg) {
        TimeRow(time: nil) { }
        TimeRow(time: "6:00 PM") { }
        TimeRow(time: "6:00 PM", isByDay: true) { }
        TimeRow(
            time: "6:00 PM",
            differing: [
                .init(name: "Tue", spokenName: "Tuesday", time: "7:00 AM"),
                .init(name: "Sat", spokenName: "Saturday", time: "9:00 AM"),
            ],
            isByDay: true,
        ) { }
    }
    .padding(Spacing.md)
    .frame(maxHeight: .infinity)
    .background(Color.pp(.background))
}
