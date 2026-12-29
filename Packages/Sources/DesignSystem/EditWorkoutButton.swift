import SwiftUI

/// A finished workout's way to the workout itself, across from its day (`FinishedDay`), in the gray
/// capsule the workout's own day has (`NextMenu`), with no chevron: it opens no menu.
public struct EditWorkoutButton: View {
    private let action: () -> Void

    public init(action: @escaping () -> Void) {
        self.action = action
    }

    /// How far past its capsule it takes touches, as the workout's own day does.
    private static let touchOutset = Spacing.sm

    public var body: some View {
        Button(action: action) {
            Text("Edit workout")
                .font(.ppRowDetail)
                .foregroundStyle(.pp(.textPrimary))
                .padding(.horizontal, Spacing.md - Spacing.xs)
                .padding(.vertical, Spacing.xs + Spacing.xxs)
                .background(.pp(.pill), in: .capsule)
                .fixedSize()
                .padding(Self.touchOutset)
                .contentShape(.rect)
        }
        .buttonStyle(.plain)
        // The touch room, given back to the layout.
        .padding(-Self.touchOutset)
        .accessibilityIdentifier("finished.editWorkout")
    }
}

#Preview {
    BesideOrUnder {
        DayAndLength(length: "42 min") { FinishedDay(day: "Thu, Dec 24", spoken: "") }
        EditWorkoutButton { }
    }
    .padding()
    .background(Color.pp(.background))
}
