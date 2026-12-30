import SwiftUI

/// One line of a sheet on a card of its own, the fill `TimeCard` and `ReminderCard` have: a
/// subroutine's Name, and "Remove subroutine" under them.
public struct SheetCard<Content: View>: View {
    private let content: Content

    public init(@ViewBuilder content: () -> Content) {
        self.content = content()
    }

    public var body: some View {
        content
            .padding(.horizontal, ValueRowFill.inset)
            .padding(.vertical, Spacing.sm)
            .frame(maxWidth: .infinity, minHeight: Touch.minimum + Spacing.sm)
            .valueRowFill()
            .contentShape(.rect)
    }
}

#Preview {
    VStack(spacing: Spacing.sm) {
        SheetCard {
            HStack {
                Text("Name")
                Spacer()
                Text("Evening")
            }
        }
        Button(role: .destructive) { } label: {
            SheetCard { Text("Remove subroutine") }
        }
    }
    .padding(Spacing.md)
    .background(Color.pp(.background))
}
