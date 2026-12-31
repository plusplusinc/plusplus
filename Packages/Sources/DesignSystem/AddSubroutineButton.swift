import SwiftUI

/// "Add subroutine", under Routine's cards: a capsule as wide as they are and in their fill, a
/// green + and its words centered.
public struct AddSubroutineButton: View {
    private let add: () -> Void

    public init(add: @escaping () -> Void) {
        self.add = add
    }

    public var body: some View {
        Button(action: add) {
            HStack(alignment: .firstTextBaseline, spacing: Spacing.sm) {
                Image(systemName: "plus")
                    .fontWeight(.semibold)
                    .foregroundStyle(.pp(.accentThin))
                    .accessibilityHidden(true)
                Text("Add subroutine")
                    .foregroundStyle(.pp(.textPrimary))
            }
            .font(.ppWorkoutName)
        }
        .buttonStyle(.cardPill)
    }
}

#Preview {
    AddSubroutineButton { }
        .padding(Spacing.md)
        .background(Color.pp(.background))
}
