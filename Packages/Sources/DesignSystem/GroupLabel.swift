import SwiftUI

/// The label over a card or a group of them, as on Settings: the headings' style, as "Also needs"
/// is (`NeedsHeader`), a step above its cards.
public struct GroupLabel: View {
    private let title: String

    public init(_ title: String) {
        self.title = title
    }

    public var body: some View {
        Text(title)
            .font(.ppRowDetail)
            .fontWeight(.semibold)
            .foregroundStyle(.pp(.textSecondary))
            .accessibilityAddTraits(.isHeader)
            // In by a card's own inset, so it starts where the card's content does.
            .padding(.leading, Spacing.md)
            .padding(.bottom, Spacing.sm)
    }
}
