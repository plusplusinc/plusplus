import DesignSystem
import SwiftUI
import WorkoutStore

/// Routine's order: Shuffle, on or off, on the system's switch in a card of its own, as
/// Settings' switches; off loops (`WeekPlan.Ordering`). One switch, so there is no second option
/// to read as also on, or to tap off. Under it, what the order does now.
struct OrderingSwitch: View {
    @Binding var chosen: WeekPlan.Ordering

    var body: some View {
        VStack(alignment: .leading, spacing: Spacing.sm) {
            Card("Order") {
                Toggle(isOn: Binding(
                    get: { chosen == .shuffle },
                    set: { chosen = $0 ? .shuffle : .loop },
                )) {
                    Text("Shuffle")
                        .font(.ppWorkoutName)
                        .foregroundStyle(.pp(.textPrimary))
                }
                .accessibilityIdentifier("week.shuffle")
                .padding(.vertical, Spacing.sm + Spacing.xs)
            }
            Text(
                chosen == .loop
                    ? "Repeats the workouts in order"
                    : "Picks the next workout automatically",
            )
            .font(.ppRowDetail)
            .foregroundStyle(.pp(.textSecondary))
            .padding(.horizontal, Spacing.md)
        }
    }
}

#Preview {
    @Previewable @State var chosen = WeekPlan.Ordering.loop
    OrderingSwitch(chosen: $chosen)
        .padding()
        .background(Color.pp(.background))
}
