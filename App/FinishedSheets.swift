import DesignSystem
import Session
import SwiftUI
import WorkoutStore

/// A finished workout's exercise, opened from its row: its sets (`DoneSets`), one alone opening at
/// once (`FinishedSetSheet`), over its cues and comments as they are now.
struct FinishedExerciseSheet: View {
    let item: FinishedItem
    /// The workout it was done in.
    let finished: WorkoutSession.ID
    let session: AppSession

    @State private var isShowingComments = false
    @Environment(\.locale) private var locale

    var body: some View {
        let sets = item.logged.sets(locale: locale)
        if sets.count == 1, !sets[0].editable.isEmpty {
            FinishedSetSheet(
                name: item.name,
                set: sets[0],
                correct: correct,
                showsPage: isShowingComments,
            ) { words }
        } else {
            FittingSheet(title: item.name, showsPage: isShowingComments) {
                VStack(alignment: .leading, spacing: Spacing.sm) {
                    DoneSets(item: item, correct: correct)
                        .padding(.vertical, Spacing.sm)
                    words
                }
            }
        }
    }

    @ViewBuilder private var words: some View {
        if let exercise = item.logged.exercise {
            FinishedCues(exercise: exercise, session: session)
            ExerciseComments(id: exercise.id, session: session, finished: finished) {
                isShowingComments = $0
            }
        }
    }

    private func correct(_ set: PlannedSet, to numbers: SetNumbers) {
        session.correct(set, to: numbers, in: finished)
    }
}

/// An exercise's cues under its sets in a finished workout, opened for writing as in its own sheet
/// (`ExerciseSheet`).
private struct FinishedCues: View {
    let exercise: Exercise
    let session: AppSession

    @State private var isWriting = false
    /// As last saved here, shown while the save lands.
    @State private var saved: String?
    @Environment(\.weightUnit) private var weightUnit

    var body: some View {
        let cues = saved ?? exercise.note
        CuesCard(text: cues) { isWriting = true }
            .sheet(isPresented: $isWriting) {
                CuesSheet(text: cues) { draft in
                    let trimmed = draft.trimmedNote
                    guard trimmed != cues else { return }
                    saved = trimmed
                    Task {
                        await session.setNote(trimmed, of: exercise.id, weightUnit: weightUnit)
                    }
                }
            }
    }
}

/// A set of a finished workout, to put right, opened from its sets (`DoneSets`): the workout's own
/// rows for its
/// reps, time, or distance and its weight, or each of its sides'. The checkmark keeps what was
/// changed, of both sides (`FittingSheet`). An exercise's one set has what else its sheet holds
/// under it (`FinishedExerciseSheet`).
struct FinishedSetSheet<Under: View>: View {
    let name: String
    let set: ReviewedSet
    let correct: (PlannedSet, SetNumbers) -> Void
    /// Whether `under` shows a page of its own.
    var showsPage = false
    @ViewBuilder let under: Under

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
            subtitle: set.title,
            confirming: .init(isChanged: !edits.isEmpty) {
                for edit in edits {
                    correct(edit.id, edit.numbers)
                }
            },
            showsPage: showsPage,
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
                under
            }
        }
        // Not from the first layout, before the sheet has its width: a ruler then landed off its
        // value.
        .onAppear { open = .target }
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
/// (`RowSets`). A tap on one opens it over this, to put right.
struct DoneSets: View {
    let item: FinishedItem
    let correct: (PlannedSet, SetNumbers) -> Void

    @State private var opened: Opened?
    @Environment(\.locale) private var locale

    /// By the set, not its place: one the Watch sends late can land ahead of it.
    private struct Opened: Identifiable {
        let id: PlannedSet
    }

    var body: some View {
        let sets = item.logged.sets(locale: locale)
        let halves = Set(sets.indices.filter { sets[$0].isOneSide })
        RowSets(
            progress: SetProgress(
                done: sets.count,
                total: sets.count,
                sidesDone: item.logged.isPerSide ? 0 : nil,
                doneSets: Set(sets.indices).subtracting(halves),
                halfSets: halves,
                spoken: "Sets",
            ),
            marks: sets.map { mark($0) },
        ) { opened = Opened(id: sets[$0].id) }
            .sheet(item: $opened) { opened in
                if let set = sets.first(where: { $0.id == opened.id }) {
                    FinishedSetSheet(name: item.name, set: set, correct: correct) { }
                }
            }
    }

    private func mark(_ set: ReviewedSet) -> SetMark {
        SetMark(
            full: set.label.full,
            short: set.label.short,
            state: .logged,
            opens: !set.editable.isEmpty,
            spoken: set.spoken,
        )
    }
}
