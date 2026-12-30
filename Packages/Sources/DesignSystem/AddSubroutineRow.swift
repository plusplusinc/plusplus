import SwiftUI

/// "Add subroutine", under Routine's cards: a card of its own, all of it the button, with a
/// green + and its words.
public struct AddSubroutineRow: View {
    private let add: () -> Void

    public init(add: @escaping () -> Void) {
        self.add = add
    }

    public var body: some View {
        Button(action: add) {
            Card {
                PlusLabel("Add subroutine", gap: Spacing.md)
                    .padding(.vertical, Spacing.sm + Spacing.xs)
                    .frame(minHeight: Touch.minimum)
            }
            .contentShape(.rect(cornerRadius: Radius.card, style: .continuous))
        }
        .buttonStyle(.plain)
    }
}

/// A green + and what it adds, in primary text at a workout's name's size, `gap` between them.
struct PlusLabel: View {
    private let title: String
    private let gap: CGFloat

    init(_ title: String, gap: CGFloat) {
        self.title = title
        self.gap = gap
    }

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: gap) {
            Image(systemName: "plus")
                .fontWeight(.semibold)
                .foregroundStyle(.pp(.accentThin))
                .accessibilityHidden(true)
            Text(title)
                .foregroundStyle(.pp(.textPrimary))
                .multilineTextAlignment(.leading)
        }
        .font(.ppWorkoutName)
    }
}

#Preview {
    AddSubroutineRow { }
        .padding(Spacing.md)
        .background(Color.pp(.background))
}
