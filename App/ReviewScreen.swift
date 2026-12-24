import DesignSystem
import Session
import SwiftUI
import WorkoutStore

/// Every set of the workout just finished, pushed onto the screen after it: each exercise in the
/// order done, its sets under it with their numbers in purple and, where they went over or under
/// the plan, an arrow and the plan's own. A tap on a set opens it to put it right (`SetSheet`),
/// in Log and, for an exercise whose plan took what was done, in the plan too.
struct ReviewScreen: View {
    let session: AppSession

    @State private var fixing: Fixing?
    @Environment(\.locale) private var locale

    /// A set being put right.
    private struct Fixing: Identifiable {
        let reviewed: ReviewedSet
        let row: WorkoutExercise

        var id: PlannedSet {
            reviewed.id
        }
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Spacing.xl) {
                let exercises = session.finished?.review(locale: locale) ?? []
                if exercises.contains(where: { $0.sets.contains { !$0.parts.isEmpty } }) {
                    Text("Tap a set to fix it.")
                        .font(.ppRowDetail)
                        .foregroundStyle(.pp(.textSecondary))
                }
                ForEach(exercises) { exercise in
                    VStack(alignment: .leading, spacing: 0) {
                        Text(exercise.name)
                            .font(.ppRowTitle)
                            .foregroundStyle(.pp(.textPrimary))
                            .accessibilityAddTraits(.isHeader)
                            .padding(.bottom, Spacing.xs)
                        ForEach(exercise.sets) { set in
                            row(set)
                                .overlay(alignment: .bottom) { RowLine() }
                        }
                    }
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, Spacing.md)
            .padding(.top, Spacing.md)
            .padding(.bottom, Spacing.xl)
        }
        .background { Color.pp(.background).ignoresSafeArea() }
        .navigationTitle("Review")
        .navigationBarTitleDisplayMode(.inline)
        .sheet(item: $fixing) { sheet($0) }
    }

    private func row(_ set: ReviewedSet) -> some View {
        let item = session.finished?.workout.exercises.first { $0.id == set.id.row }
        let opens: (() -> Void)? = item.flatMap { item in
            guard !set.parts.isEmpty else { return nil }
            return { fixing = Fixing(reviewed: set, row: item) }
        }
        return ReviewSetRow(
            set.title,
            done: set.done,
            planned: set.planned,
            standings: (set.isMore ? [.more] : []) + (set.isLess ? [.less] : []),
            spoken: set.spoken,
            open: opens,
        )
    }

    @ViewBuilder
    private func sheet(_ fixing: Fixing) -> some View {
        if let part = fixing.reviewed.parts.first {
            SetSheet(
                item: Binding {
                    session.finished?.numbers(of: fixing.id).map { fixing.row.at($0) }
                        ?? fixing.row
                } set: { changed in
                    session.correct(
                        fixing.id,
                        to: changed.plannedNumbers(round: fixing.id.round),
                    )
                },
                title: fixing.reviewed.title,
                parts: fixing.reviewed.parts,
                footnote: "Changes this set in Log.",
                opensOn: part,
            )
        }
    }
}
