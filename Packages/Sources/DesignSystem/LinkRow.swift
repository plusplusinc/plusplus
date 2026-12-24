import SwiftUI

/// The label of a button that goes to another place in the app: the place's icon, a title that
/// wraps, and a forward chevron, alone on a `Card`'s ground. At least a tap target tall; VoiceOver
/// reads the title. At the accessibility sizes the title takes the icon's room, too narrow a line
/// breaking its words.
public struct LinkRow: View {
    private let title: String
    private let systemImage: String
    @Environment(\.dynamicTypeSize) private var typeSize

    public init(_ title: String, systemImage: String) {
        self.title = title
        self.systemImage = systemImage
    }

    public var body: some View {
        HStack(spacing: Spacing.md) {
            if !typeSize.isAccessibilitySize {
                Image(systemName: systemImage)
                    .accessibilityHidden(true)
            }
            Text(title)
                .multilineTextAlignment(.leading)
                .frame(maxWidth: .infinity, alignment: .leading)
            Image(systemName: "chevron.forward")
                .font(.ppCaption.weight(.semibold))
                .foregroundStyle(.pp(.textSecondary))
                .accessibilityHidden(true)
        }
        .font(.ppRowTitle)
        .foregroundStyle(.pp(.textPrimary))
        .padding(.vertical, Spacing.sm + Spacing.xs)
        .frame(minHeight: Touch.minimum)
        .padding(.horizontal, Spacing.md)
        .background(
            Color.pp(.well),
            in: .rect(cornerRadius: Radius.card, style: .continuous),
        )
        .contentShape(.rect)
        .accessibilityElement(children: .combine)
    }
}

#Preview {
    LinkRow("Leg workouts", systemImage: "checklist")
        .padding(Spacing.md)
        .background(Color.pp(.background))
}
