import DesignSystem
import Session
import SwiftUI
import WorkoutStore

/// Balance: the muscle groups by their sets in the period, fewest first. A row pushes the group's
/// own screen (`MuscleGroupScreen`), and back returns to Balance as it was left.
extension LogScreen {
    /// Its "Sets" caption, a heading for VoiceOver's rotor, over the muscle groups.
    func balanceTab(_ log: WorkoutLog) -> some View {
        let balance = log.balance(in: session.exercises, now: now, calendar: calendar)
        let most = balance.mostSets
        return VStack(alignment: .leading, spacing: 0) {
            Text("Sets")
                .font(.ppRowDetail)
                .foregroundStyle(.pp(.textSecondary))
                .accessibilityAddTraits(.isHeader)
                .padding(.bottom, Spacing.md)
            // No line between the groups: their bars part them, a section's room apart, half of
            // it each row's own, so the whole of it takes a tap.
            VStack(alignment: .leading, spacing: 0) {
                ForEach(balance.groups) { group in
                    groupRow(group, most: most)
                }
            }
            .padding(.vertical, -Spacing.lg / 2)
        }
    }

    private func groupRow(_ group: GroupRecency, most: Int) -> some View {
        Button {
            session.openGroup(AppSession.GroupPage(group.group))
        } label: {
            CountRow(
                group.group.name,
                count: group.sets.localized(locale),
                fraction: most > 0 ? Double(group.sets) / Double(most) : 0,
                isStressed: group.isMissed,
                spoken: group.spokenText(locale: locale),
            )
            .padding(.vertical, Spacing.lg / 2)
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("log.group")
    }
}
