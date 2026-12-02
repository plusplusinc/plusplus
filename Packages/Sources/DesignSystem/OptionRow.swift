import SwiftUI

/// One of a few options on a card, exactly one chosen, as Routine's Loop and Shuffle: its name
/// at a workout's size, under it a gray line on what it does, wrapping as it needs, and the
/// app's choice mark at its trailing edge, `SettingRow`'s: a green `checkmark.circle.fill` while
/// chosen, a gray `circle` not, at a row title's size, the two crossfading. A line under it, as
/// the app's lists draw it, but under the card's last. A tap chooses it, a selection tick as it
/// becomes chosen. VoiceOver reads it as one button, selected while chosen: its name, then its
/// line.
public struct OptionRow: View {
    private let title: String
    private let detail: String
    private let isChosen: Bool
    private let isLast: Bool
    private let choose: () -> Void

    public init(
        _ title: String,
        detail: String,
        isChosen: Bool,
        isLast: Bool = false,
        choose: @escaping () -> Void,
    ) {
        self.title = title
        self.detail = detail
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
            .padding(.vertical, Spacing.md)
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(title)
        .accessibilityValue(detail)
        .accessibilityAddTraits(isChosen ? .isSelected : [])
        .overlay(alignment: .bottom) { RowLine().opacity(isLast ? 0 : 1) }
        .sensoryFeedback(.selection, trigger: isChosen) { _, chosen in chosen }
    }
}

#Preview {
    VStack(spacing: 0) {
        OptionRow("Loop", detail: "Repeats the workouts in order", isChosen: true) { }
        OptionRow(
            "Shuffle",
            detail: "Picks the next workout automatically",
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
