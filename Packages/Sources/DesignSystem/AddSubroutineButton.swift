import SwiftUI

/// "Add subroutine", under Routine's cards: the capsule "Add workout" is, as wide as the cards,
/// its + and words centered.
public struct AddSubroutineButton: View {
    private let add: () -> Void

    public init(add: @escaping () -> Void) {
        self.add = add
    }

    public var body: some View {
        Button(action: add) {
            PlusLabel("Add subroutine")
        }
        .buttonStyle(.widePill)
    }
}

/// A green + and what it adds, in primary text at a workout's name's size.
struct PlusLabel: View {
    private let title: String

    init(_ title: String) {
        self.title = title
    }

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: Spacing.sm) {
            Image(systemName: "plus")
                .fontWeight(.semibold)
                .foregroundStyle(.pp(.accentThin))
                .accessibilityHidden(true)
            Text(title)
                .foregroundStyle(.pp(.textPrimary))
        }
        .font(.ppWorkoutName)
    }
}

#Preview {
    AddSubroutineButton { }
        .padding(Spacing.md)
        .background(Color.pp(.background))
}
