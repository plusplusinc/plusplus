import DesignSystem
import SwiftUI
import WorkoutStore

/// Routine's order: Shuffle, on or off, on the system's switch in a card of its own, as
/// Settings' switches; off loops (`Subroutine.Ordering`). One switch, so there is no second option
/// to read as also on, or to tap off. No line under it: the rows rearranging as it turns says
/// what Shuffle does.
struct OrderingSwitch: View {
    @Binding var chosen: Subroutine.Ordering

    var body: some View {
        Card("Order") {
            Toggle(isOn: Binding(
                get: { chosen == .shuffle },
                set: { chosen = $0 ? .shuffle : .loop },
            )) {
                Text("Shuffle")
                    .font(.ppWorkoutName)
                    .foregroundStyle(.pp(.textPrimary))
            }
            .accessibilityIdentifier("routine.shuffle")
            .padding(.vertical, Spacing.sm + Spacing.xs)
        }
    }
}

#Preview {
    @Previewable @State var chosen = Subroutine.Ordering.loop
    OrderingSwitch(chosen: $chosen)
        .padding()
        .background(Color.pp(.background))
}
