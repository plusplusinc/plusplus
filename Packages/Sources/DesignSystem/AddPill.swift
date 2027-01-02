import SwiftUI

/// What adds to a page of cards, under them, such as Routine's "Add subroutine": a capsule as wide
/// as they are and in their fill, a green + and its words centered. Given other words in an
/// animation, the old are gone before the new come. One that moves as its words change is a
/// `geometryGroup()` where it is used: there, not here, as the group rounds the words' place by
/// itself, which moved them a pixel on every pill at the largest text size.
public struct AddPill: View {
    private let title: LocalizedStringResource
    private let add: () -> Void

    public init(_ title: LocalizedStringResource, add: @escaping () -> Void) {
        self.title = title
        self.add = add
    }

    public var body: some View {
        Button(action: add) {
            ZStack {
                HStack(alignment: .firstTextBaseline, spacing: Spacing.sm) {
                    GreenPlus()
                    Text(title)
                        .foregroundStyle(.pp(.textPrimary))
                }
                .id(String(localized: title))
                .transition(.fadeThrough)
            }
            .font(.ppWorkoutName)
        }
        .buttonStyle(.cardPill)
    }
}

/// "Add section", under a workout's sections' cards, as far from them as they are from each other.
public struct AddSectionButton: View {
    private let add: () -> Void

    public init(add: @escaping () -> Void) {
        self.add = add
    }

    public var body: some View {
        AddPill("Add section", add: add)
            .padding(.top, Spacing.sm + Spacing.xxs)
    }
}

#Preview {
    AddPill("Add subroutine") { }
        .padding(Spacing.md)
        .background(Color.pp(.background))
}
