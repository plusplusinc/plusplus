import SwiftUI

/// A card of rows, as a subroutine's on Routine: a rounded `well`, sunk a step below the screen,
/// or on Void's black a step above it, with no border or shadow, and not clipping, so a row
/// swiped open runs past it to the screen's edge. Its content is inset `Spacing.md` at the sides
/// and not at all above and below: the rows give their own room.
public struct Card<Content: View>: View {
    private let content: Content

    public init(@ViewBuilder content: () -> Content) {
        self.content = content()
    }

    public var body: some View {
        // One stack, so the card is one ground under every row, not one each.
        VStack(alignment: .leading, spacing: 0) {
            content
        }
        .padding(.horizontal, Spacing.md)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            Color.pp(.well),
            in: .rect(cornerRadius: Radius.card, style: .continuous),
        )
    }
}

#Preview {
    Card {
        ForEach(["Push", "Pull", "Legs"], id: \.self) { SubroutineRow($0) }
    }
    .padding(.horizontal, Spacing.md)
    .frame(maxHeight: .infinity, alignment: .top)
    .background(Color.pp(.background))
}
