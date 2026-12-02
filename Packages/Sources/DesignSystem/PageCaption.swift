import SwiftUI

/// A page's caption over what follows it, as Routine's "Preview" over its schedule: small,
/// semibold, gray, and a header to VoiceOver.
public struct PageCaption: View {
    private let title: String

    public init(_ title: String) {
        self.title = title
    }

    public var body: some View {
        Text(title)
            .font(.ppCaption)
            .fontWeight(.semibold)
            .foregroundStyle(.pp(.textSecondary))
            .accessibilityAddTraits(.isHeader)
    }
}

#Preview {
    PageCaption("Preview")
        .padding(Spacing.md)
        .background(Color.pp(.background))
}
