#if os(iOS)
import SwiftUI

/// A list's row that makes a new item: a green + and its words, in the rows' own color and weight.
/// The line of the row beside it starts at the +, not at its words.
public struct NewItemLabel: View {
    private let title: String

    public init(_ title: String) {
        self.title = title
    }

    public var body: some View {
        HStack(spacing: Spacing.md) {
            GreenPlus()
            Text(title)
                .foregroundStyle(Color.pp(.textPrimary))
        }
        .alignmentGuide(.listRowSeparatorLeading) { $0[.leading] }
    }
}

#Preview {
    List {
        NewItemLabel("New progression")
        Text("Push-ups")
    }
    .listStyle(.plain)
}
#endif
