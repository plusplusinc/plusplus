import DesignSystem
import Session
import SwiftUI
import WorkoutStore

/// A set of a finished workout, to put right, opened from its bar: the workout's own rows for its
/// reps, time, or distance and its weight, or each of its sides'. The checkmark keeps what was
/// changed, of both sides (`FittingSheet`).
struct FinishedSetSheet: View {
    let name: String
    let set: ReviewedSet
    let correct: (PlannedSet, SetNumbers) -> Void

    /// The set, or each side of it, as changed here.
    @State private var changed: [PlannedSet: WorkoutExercise] = [:]
    @State private var open: PlanPart?
    @State private var picked: PlannedSet?
    @Environment(\.locale) private var locale
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    /// What the checkmark has to keep.
    private var edits: [(id: PlannedSet, numbers: SetNumbers)] {
        let sides = set.editable
        return sides.compactMap { side in
            let numbers = row(of: side).plannedNumbers(round: 1)
            return numbers == side.row.plannedNumbers(round: 1) ? nil : (side.id, numbers)
        }
    }

    var body: some View {
        FittingSheet(
            title: name,
            subtitle: "\(set.title), what you did",
            confirming: .init(isChanged: !edits.isEmpty) {
                for edit in edits {
                    correct(edit.id, edit.numbers)
                }
            },
        ) {
            VStack(alignment: .leading, spacing: Spacing.sm) {
                if let shown = set.editable.first(where: { $0.id == picked }) ?? set.editable
                    .first
                {
                    if set.editable.count > 1 {
                        SideChoice(
                            set.editable.map {
                                .init(id: $0.id, item: row(of: $0), locale: locale)
                            },
                            picked: shown.id,
                        ) { side in
                            withAnimation(reduceMotion ? nil : .quickChange) { picked = side }
                        }
                    }
                    rows(shown)
                        // Each side's own, so a ruler still coasting lands on the side it was
                        // moved on.
                        .id(shown.id)
                        .transition(.identity)
                }
            }
        }
        .onAppear { open = .target } // As in `NextTimeSheet`.
    }

    private func rows(_ side: EditableSet) -> some View {
        VStack(alignment: .leading, spacing: Spacing.sm) {
            ForEach(side.parts, id: \.self) { part in
                PlanValueRow<EmptyView, EmptyView>(
                    item: Binding { row(of: side) } set: { changed[side.id] = $0 },
                    part: part,
                    isOpen: open == part,
                    onToggle: {
                        withAnimation(reduceMotion ? nil : .tapChange) {
                            open = open == part ? nil : part
                        }
                    },
                )
            }
        }
    }

    private func row(of side: EditableSet) -> WorkoutExercise {
        changed[side.id] ?? side.row
    }
}

/// What a row asks for next time, exactly and by set, opened from its figures: the exercise
/// sheet's own rows, one open at a time. The checkmark keeps what was changed (`FittingSheet`).
struct NextTimeSheet: View {
    let session: AppSession
    let finished: FinishedWorkout
    let row: WorkoutExercise
    let opensOn: PlanPart

    /// The row as the sheet opened, and as changed here.
    @State private var original: WorkoutExercise
    @State private var changed: WorkoutExercise
    @State private var open: PlanPart?
    /// The motion the sheet grows and shrinks in, as what it holds changes.
    @State private var motion = Animation.tapChange
    @Environment(\.locale) private var locale
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    init(
        session: AppSession,
        finished: FinishedWorkout,
        row: WorkoutExercise,
        opensOn: PlanPart,
    ) {
        self.session = session
        self.finished = finished
        self.row = row
        self.opensOn = opensOn
        _original = State(initialValue: row)
        _changed = State(initialValue: row)
    }

    var body: some View {
        FittingSheet(
            title: row.exercise.name,
            subtitle: "Next time",
            motion: motion,
            confirming: .init(isChanged: isChanged) {
                guard isChanged else { return }
                // Over the row as it is now: a set the Watch sent late may have changed it.
                session.setNext(row.id, row.plan.merging(changed.plan, since: original.plan))
            },
        ) {
            rows
        }
        // Not from the first layout, before the sheet has its width: a ruler then landed off its
        // value.
        .onAppear { open = opensOn }
    }

    private var isChanged: Bool {
        changed.plan != original.plan
    }

    private var rows: some View {
        let word = WorkoutExercise.progressWord(inRounds: finished.workout.goesInRounds(row.id))
        let partners = finished.workout.partnerNames(of: row.id)
        return VStack(spacing: Spacing.sm) {
            ForEach(finished.partsToSet(of: row.id), id: \.self) { part in
                let isRounds = part == .sets && partners != nil
                PlanValueRow<EmptyView, EmptyView>(
                    item: $changed,
                    part: part,
                    label: isRounds ? "Rounds" : nil,
                    note: isRounds ? partners.map { "Shared with \($0)" } : nil,
                    spokenValue: isRounds ? changed.value(of: part, locale: locale) : nil,
                    isOpen: open == part,
                    onToggle: { animate(.tapChange) { open = open == part ? nil : part } },
                    bySet: .init(word: word) { change in animate(.roll, change) },
                )
            }
        }
    }

    /// Makes `change` in `animation`, the sheet's height with it; at once with Reduce Motion.
    private func animate(_ animation: Animation, _ change: () -> Void) {
        motion = animation
        withAnimation(reduceMotion ? nil : animation, change)
    }
}
