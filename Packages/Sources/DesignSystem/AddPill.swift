import SwiftUI

/// What adds to a page of cards, under them, such as Routine's "Create subroutine": a capsule as
/// wide as they are and in their fill, a green + and its words centered.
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

/// "Create section", under a workout's sections' cards, as far from them as they are from each
/// other.
public struct AddSectionButton: View {
    private let add: () -> Void

    public init(add: @escaping () -> Void) {
        self.add = add
    }

    public var body: some View {
        AddPill("Create section", add: add)
            .padding(.top, Spacing.sm + Spacing.xxs)
    }
}

#Preview {
    AddPill("Create subroutine") { }
        .padding(Spacing.md)
        .background(Color.pp(.background))
}
