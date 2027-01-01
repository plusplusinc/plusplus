import SwiftUI

/// "Add subroutine", under Routine's cards: a capsule as wide as they are and in their fill, a
/// green + and its words centered.
public struct AddSubroutineButton: View {
    private let add: () -> Void

    public init(add: @escaping () -> Void) {
        self.add = add
    }

    public var body: some View {
        AddCardButton(words: "Add subroutine", add: add)
    }
}

/// "Add section", under a workout's sections' cards: Routine's "Add subroutine", which adds a card
/// the same way.
public struct AddSectionButton: View {
    private let add: () -> Void

    public init(add: @escaping () -> Void) {
        self.add = add
    }

    public var body: some View {
        AddCardButton(words: "Add section", add: add)
    }
}

private struct AddCardButton: View {
    let words: String
    let add: () -> Void

    var body: some View {
        Button(action: add) {
            HStack(alignment: .firstTextBaseline, spacing: Spacing.sm) {
                GreenPlus()
                Text(words)
                    .foregroundStyle(.pp(.textPrimary))
            }
            .font(.ppWorkoutName)
        }
        .buttonStyle(.cardPill)
    }
}

#Preview {
    VStack {
        AddSubroutineButton { }
        AddSectionButton { }
    }
    .padding(Spacing.md)
    .background(Color.pp(.background))
}
