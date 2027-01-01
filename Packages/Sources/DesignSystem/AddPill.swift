import SwiftUI

/// What adds to a page of cards, under them, such as Routine's "Add subroutine": a capsule as wide
/// as they are and in their fill, a green + and its words centered.
public struct AddPill: View {
    private let title: LocalizedStringKey
    private let add: () -> Void

    public init(_ title: LocalizedStringKey, add: @escaping () -> Void) {
        self.title = title
        self.add = add
    }

    public var body: some View {
        Button(action: add) {
            HStack(alignment: .firstTextBaseline, spacing: Spacing.sm) {
                GreenPlus()
                Text(title)
                    .foregroundStyle(.pp(.textPrimary))
            }
            .font(.ppWorkoutName)
        }
        .buttonStyle(.cardPill)
    }
}

#Preview {
    AddPill("Add subroutine") { }
        .padding(Spacing.md)
        .background(Color.pp(.background))
}
