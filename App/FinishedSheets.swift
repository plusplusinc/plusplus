import DesignSystem
import Session
import SwiftUI
import WorkoutStore

/// A set of a finished workout, to put right, opened from its sets (`DoneSets`): the workout's own
/// rows for its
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

/// What was done of a finished workout's exercise: its sets as the workout's own sheet has them
/// (`RowSets`), an arrow where one went over or under its plan, and any left undone a gray bar. A
/// tap on one opens it over this, to put right.
struct DoneSets: View {
    let item: FinishedItem
    let showsPlan: Bool
    let correct: (PlannedSet, SetNumbers) -> Void

    @State private var opened: Opened?
    @Environment(\.locale) private var locale

    private struct Opened: Identifiable {
        let id: Int
    }

    var body: some View {
        let sets = item.logged?.sets(locale: locale) ?? []
        let total = max(item.setsPlanned ?? 0, sets.count)
        let halves = Set(sets.indices.filter { sets[$0].isOneSide })
        RowSets(
            progress: SetProgress(
                done: sets.count,
                total: total,
                sidesDone: item.logged?.isPerSide == true ? 0 : nil,
                doneSets: Set(sets.indices).subtracting(halves),
                halfSets: halves,
                spoken: "What you did",
            ),
            marks: sets.map { mark($0) }
                // A set never done has a bar and nothing to say under it.
                + Array(
                    repeating: SetMark(full: "", short: "", state: .toCome, opens: false),
                    count: total - sets.count,
                ),
        ) { opened = Opened(id: $0) }
            .sheet(item: $opened) { opened in
                if sets.indices.contains(opened.id) {
                    FinishedSetSheet(name: item.name, set: sets[opened.id], correct: correct)
                }
            }
    }

    private func mark(_ set: ReviewedSet) -> SetMark {
        SetMark(
            full: set.label.full,
            short: set.label.short,
            state: .logged,
            opens: !set.editable.isEmpty,
            standing: !showsPlan || set.isMore == set.isLess ? .same : set.isMore ? .more : .less,
            spoken: set.spoken + (showsPlan ? set.spokenPlan : ""),
        )
    }
}

/// What a row asks for next time, exactly and by set: the exercise sheet's own rows, one open at a
/// time, over `footer`. The checkmark keeps what was changed (`FittingSheet`).
struct NextTimeSheet<Footer: View>: View {
    let session: AppSession
    let finished: FinishedWorkout
    let row: WorkoutExercise
    let footer: Footer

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
        @ViewBuilder footer: () -> Footer,
    ) {
        self.session = session
        self.finished = finished
        self.row = row
        self.footer = footer()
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
            VStack(alignment: .leading, spacing: Spacing.sm) {
                rows
                footer
            }
        }
        // Not from the first layout, before the sheet has its width: a ruler then landed off its
        // value.
        .onAppear { open = .target }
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
