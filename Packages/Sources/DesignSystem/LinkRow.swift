import SwiftUI

/// A row in a card that goes to another place in the app: a title saying what is there, its
/// numbers in SF Mono, over a quieter line saying where that is, and a forward chevron. Both
/// lines wrap. The caller makes it a button. At least a tap target tall; VoiceOver reads it as
/// one element.
public struct LinkRow: View {
    private let title: String
    private let detail: String

    public init(_ title: String, detail: String) {
        self.title = title
        self.detail = detail
    }

    public var body: some View {
        HStack(spacing: Spacing.sm) {
            VStack(alignment: .leading, spacing: Spacing.xxs) {
                Text(AttributedString.monoNumbers(title, font: .ppRowTitleNumber))
                    .font(.ppRowTitle)
                    .foregroundStyle(.pp(.textPrimary))
                    .accessibilityLabel(title)
                Text(detail)
                    .font(.ppRowDetail)
                    .foregroundStyle(.pp(.textSecondary))
            }
            .multilineTextAlignment(.leading)
            .frame(maxWidth: .infinity, alignment: .leading)
            Image(systemName: "chevron.forward")
                .font(.ppCaption.weight(.semibold))
                .foregroundStyle(.pp(.textSecondary))
                .accessibilityHidden(true)
        }
        .padding(.vertical, Spacing.sm + Spacing.xs)
        .frame(minHeight: Touch.minimum)
        .contentShape(.rect)
        .accessibilityElement(children: .combine)
    }
}

#Preview {
    Card("Workouts for legs") {
        LinkRow("See 3 workouts for legs", detail: "In Workouts, filtered to Legs")
    }
    .padding(Spacing.md)
    .background(Color.pp(.background))
}
