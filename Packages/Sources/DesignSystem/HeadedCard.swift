import SwiftUI

/// A page's caption over what follows it, as Routine's "Days": small, semibold, gray, and a
/// header to VoiceOver.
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

/// A card of rows under its caption, as Routine's "Workouts" and "Queue": the caption above
/// the card, its leading edge on the card's content, not the card's edge; the card a rounded
/// `well`, sunk a step below the screen, or on Void's black a step above it, with no border or
/// shadow, and not clipping, so a held row's shadow spills past it. Its content is inset
/// `Spacing.md` at the sides and not at all above and below: the rows give their own room.
public struct HeadedCard<Content: View>: View {
    private let title: String
    private let content: Content

    public init(_ title: String, @ViewBuilder content: () -> Content) {
        self.title = title
        self.content = content()
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: Spacing.sm) {
            PageCaption(title)
                .padding(.horizontal, Spacing.md)
            // One stack, so the card is one ground under every row, not one each.
            VStack(alignment: .leading, spacing: 0) { content }
                .padding(.horizontal, Spacing.md)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(
                    Color.pp(.well),
                    in: .rect(cornerRadius: Radius.card, style: .continuous),
                )
        }
    }
}

#Preview {
    VStack(spacing: Spacing.lg) {
        HeadedCard("Workouts") {
            ForEach(["Push", "Pull", "Legs"], id: \.self) { name in
                OrderRow(place: 1, title: name, length: "45 min", exercises: ["Bench press"])
            }
        }
        HeadedCard("Queue") {
            QueueList([
                .init(date: "Today", spokenDate: "Today", isToday: true, workout: "Pull"),
                .init(date: "Thu 3", spokenDate: "Thursday, December 3", workout: "Legs"),
            ], emptyNote: "Choose a day to line the workouts up")
        }
    }
    .padding(.horizontal, Spacing.md)
    .frame(maxHeight: .infinity, alignment: .top)
    .background(Color.pp(.background))
}
