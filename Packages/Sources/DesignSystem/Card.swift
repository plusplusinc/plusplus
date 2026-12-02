import SwiftUI

/// A card of rows, as Routine's days, workouts, and Loop or Shuffle: a rounded `well`, sunk a
/// step below the screen, or on Void's black a step above it, with no border or shadow, and
/// not clipping, so a held row's shadow spills past it. Its content is inset `Spacing.md` at
/// the sides and not at all above and below: the rows give their own room. No caption shows;
/// VoiceOver hears the card's `name` as a header before its rows, as it heard the captions
/// these cards had.
public struct Card<Content: View>: View {
    private let name: String
    private let content: Content

    public init(_ name: String, @ViewBuilder content: () -> Content) {
        self.name = name
        self.content = content()
    }

    public var body: some View {
        // One stack, so the card is one ground under every row, not one each.
        VStack(alignment: .leading, spacing: 0) {
            SpokenHeader(name)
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

/// A heading only VoiceOver hears, before what follows it in a stack: a point tall along the
/// top, taking no room. A group's label would do, but a `.contain` group puts `ReorderStack`'s
/// hidden held card in the tree too.
public struct SpokenHeader: View {
    private let name: String

    public init(_ name: String) {
        self.name = name
    }

    public var body: some View {
        Color.clear
            .frame(maxWidth: .infinity, maxHeight: 1)
            .padding(.bottom, -1)
            .accessibilityElement()
            .accessibilityLabel(name)
            .accessibilityAddTraits(.isHeader)
    }
}

#Preview {
    VStack(spacing: Spacing.md) {
        Card("Workouts") {
            ForEach(["Push", "Pull", "Legs"], id: \.self) { name in
                OrderRow(place: 1, title: name, length: "45 min", exercises: ["Bench press"])
            }
        }
        Card("Order") {
            OptionRow("Loop", detail: "Repeats the workouts in order", isChosen: true) { }
            OptionRow(
                "Shuffle",
                detail: "Picks the next workout automatically",
                isChosen: false,
            ) { }
        }
    }
    .padding(.horizontal, Spacing.md)
    .frame(maxHeight: .infinity, alignment: .top)
    .background(Color.pp(.background))
}
