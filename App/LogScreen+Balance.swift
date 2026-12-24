import DesignSystem
import Session
import SwiftUI
import WorkoutStore

// Balance: each muscle group's sets over the period, fewest first. A tap opens a group in place,
// on a card under its bar: when it was last trained, then the saved workouts that train it, most
// sets first, each with the sets it gives the group and when it is next in the routine. A workout
// opens just that one, pushed onto Log, and back returns to Balance as it was. With two or more
// past `workoutsShown`, "See all" lists the rest there too; one more is listed at once, as its row
// takes little more room than See all's. A group no workout trains says so over Create workout, a
// new one whose Add exercise comes up on that group.

extension LogScreen {
    /// How many workouts an open group lists before See all.
    static let workoutsShown = 3

    /// Its "Sets" caption, a heading for VoiceOver's rotor, over the muscle groups.
    func balanceTab(_ log: WorkoutLog) -> some View {
        let balance = log.balance(in: session.exercises, now: now, calendar: calendar)
        let most = balance.mostSets
        let workouts = session.listed(heldWhilePushed: held)
        let next = WorkoutNext(session, calendar: calendar)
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
                    if openGroups.contains(group.group) {
                        groupCard(group, workouts: workouts.training(group.group), next: next)
                            .padding(.bottom, Spacing.lg / 2)
                            .transition(
                                reduceMotion ? AnyTransition.fade : AnyTransition(.cutAway),
                            )
                    }
                }
            }
            .padding(.vertical, -Spacing.lg / 2)
        }
    }

    private func groupRow(_ group: GroupRecency, most: Int) -> some View {
        let isOpen = openGroups.contains(group.group)
        return Button {
            // With Reduce Motion a closing card fades with its room kept, then the room closes in
            // one step: closed at once, the groups below showed through the card as it faded.
            let still: Animation? = isOpen ? .afterCardCrossfade : nil
            withAnimation(reduceMotion ? still : .tapChange) {
                if isOpen {
                    openGroups.remove(group.group)
                    fullGroups.remove(group.group)
                } else {
                    openGroups.insert(group.group)
                }
            }
        } label: {
            CountRow(
                group.group.name,
                count: group.sets.localized(locale),
                fraction: most > 0 ? Double(group.sets) / Double(most) : 0,
                isStressed: group.isMissed,
                isOpen: isOpen,
                spoken: group.spokenText(locale: locale),
            )
            .padding(.vertical, Spacing.lg / 2)
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityValue(isOpen ? "Expanded" : "Collapsed")
        .accessibilityIdentifier("log.group")
    }

    private func groupCard(
        _ group: GroupRecency,
        workouts: [GroupWorkout],
        next: WorkoutNext,
    ) -> some View {
        let showsAll = fullGroups.contains(group.group)
            || workouts.count <= Self.workoutsShown + 1
        let shown = showsAll ? workouts : Array(workouts.prefix(Self.workoutsShown))
        return Card(group.group.name) {
            Text(AttributedString.monoNumbers(
                group.lastTrainedText(locale: locale),
                font: .ppRowDetailNumber,
            ))
            .font(.ppRowDetail)
            .foregroundStyle(.pp(.textSecondary))
            .padding(.top, Spacing.md)
            .padding(.bottom, Spacing.sm)
            ForEach(shown) { item in
                RowLine()
                workoutRow(item, next: next)
            }
            if shown.count < workouts.count {
                RowLine()
                // Gone at once: fading, its words showed through the workout coming in its place.
                seeAll(workouts.count, of: group.group)
                    .transition(.identity)
            }
            if workouts.isEmpty {
                noWorkouts(for: group.group)
            }
        }
        // See all's rows are laid out in full at once: unclipped, they showed over the group
        // below until the card had grown past them.
        .clipShape(.rect(cornerRadius: Radius.card, style: .continuous))
    }

    private func workoutRow(_ item: GroupWorkout, next: WorkoutNext) -> some View {
        let name = namer.listedName(of: item.workout)
        let sets = item.setsText(locale: locale)
        let line = next.line(of: item.id)
        return Button {
            Task { await session.open(item.id, weightUnit: weightUnit, from: .log) }
        } label: {
            TrainedByRow(
                name,
                sets: sets,
                next: line?.next,
                spoken: [name, sets, line?.spoken].compactMap(\.self).joined(separator: ", "),
            )
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("log.trainedBy")
    }

    /// "See all 5", which lists the rest in place, under those already there.
    private func seeAll(_ count: Int, of group: MuscleGroup) -> some View {
        Button {
            withAnimation(reduceMotion ? nil : .tapChange) {
                _ = fullGroups.insert(group)
            }
        } label: {
            Text("See all \(count.localized(locale))")
                .font(.ppRowDetail)
                .foregroundStyle(.pp(.textPrimary))
                .frame(maxWidth: .infinity, minHeight: Touch.minimum, alignment: .leading)
                .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityLabel("See all \(count.localized(locale)) workouts")
    }

    @ViewBuilder
    private func noWorkouts(for group: MuscleGroup) -> some View {
        Text("None of your workouts train \(group.name.lowercased()).")
            .font(.ppRowDetail)
            .foregroundStyle(.pp(.textSecondary))
            .padding(.bottom, Spacing.sm)
        RowLine()
        Button {
            Task {
                await session.startNew(from: WorkoutFilter(muscleGroups: [group]), on: .log)
            }
        } label: {
            CreateLabel(title: "Create workout", detail: nil)
                .padding(.vertical, Spacing.sm)
                .frame(maxWidth: .infinity, minHeight: Touch.minimum, alignment: .leading)
                .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("log.create")
    }
}
