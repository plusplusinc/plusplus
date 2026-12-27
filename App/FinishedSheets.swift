import DesignSystem
import Session
import SwiftUI
import WorkoutStore

/// A set of a finished workout, to put right, opened from its bar: the workout's own rows for its
/// reps, time, or distance and its weight (`SetValueRows`), or each of its sides'. A change is kept
/// as it is made.
struct FinishedSetSheet: View {
    let name: String
    let set: ReviewedSet
    let correct: (PlannedSet, SetNumbers) -> Void

    @State private var open: PlanPart? = .target
    @State private var picked: PlannedSet?
    @Environment(\.locale) private var locale
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        FittingSheet(title: name, subtitle: "\(set.title), what you did") {
            VStack(alignment: .leading, spacing: Spacing.sm) {
                if let shown = set.editable.first(where: { $0.id == picked }) ?? set.editable
                    .first
                {
                    if set.editable.count > 1 {
                        SideChoice(
                            set.editable.map { .init(id: $0.id, item: $0.row, locale: locale) },
                            picked: shown.id,
                        ) { side in
                            withAnimation(reduceMotion ? nil : .quickChange) { picked = side }
                        }
                    }
                    SetValueRows(
                        item: Binding { shown.row } set: {
                            correct(shown.id, $0.plannedNumbers(round: 1))
                        },
                        parts: shown.parts,
                        open: $open,
                    )
                    // Each side's own, so a ruler still coasting lands on the side it was moved on.
                    .id(shown.id)
                    .transition(.identity)
                }
            }
        }
    }
}

/// What a row asks for next time, exactly and by set, opened from its figures: the exercise
/// sheet's own rows, one open at a time.
struct NextTimeSheet: View {
    let session: AppSession
    let finished: FinishedWorkout
    let row: WorkoutExercise.ID
    let opensOn: PlanPart

    @State private var open: PlanPart?
    @State private var hold = RulerHold<WorkoutExercise>()
    /// The motion the sheet grows and shrinks in, as what it holds changes.
    @State private var motion = Animation.tapChange
    @Environment(\.locale) private var locale
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        if let item = finished.next.exercises.first(where: { $0.id == row }) {
            FittingSheet(title: item.exercise.name, subtitle: "Next time", motion: motion) {
                rows(item)
            }
            .onAppear { open = opensOn }
            .onChange(of: item) { hold.landed() }
            // Gone while a ruler coasts: what it showed last goes out.
            .onDisappear { rulerMoved(.resting, item) }
        }
    }

    private func rows(_ item: WorkoutExercise) -> some View {
        let word = WorkoutExercise.progressWord(inRounds: finished.workout.goesInRounds(row))
        let partners = finished.workout.partnerNames(of: row)
        return VStack(spacing: Spacing.sm) {
            ForEach(finished.partsToSet(of: row), id: \.self) { part in
                let isRounds = part == .sets && partners != nil
                PlanValueRow(
                    item: Binding { hold.row(over: stored(item)) } set: { changed in
                        let stored = stored(item)
                        if let changed = hold.change(changed, stored: hold.current(stored)) {
                            session.setNext(row, changed.plan)
                        }
                    },
                    part: part,
                    label: isRounds ? "Rounds" : nil,
                    note: isRounds ? partners.map { "Shared with \($0)" } : nil,
                    spokenValue: isRounds ? item.value(of: part, locale: locale) : nil,
                    isOpen: open == part,
                    onToggle: { animate(.tapChange) { open = open == part ? nil : part } },
                    onRulerMotion: { rulerMoved($0, item) },
                    bySet: .init(word: word) { change in animate(.roll, change) },
                )
            }
        }
    }

    /// Read afresh: a change can follow another before this redraws.
    private func stored(_ item: WorkoutExercise) -> WorkoutExercise {
        session.finished?.next.exercises.first { $0.id == row } ?? item
    }

    /// A ruler's drag goes out at the lift and as it comes to rest, not on every tick.
    private func rulerMoved(_ motion: RulerMotion, _ item: WorkoutExercise) {
        if let changed = hold.move(motion, over: stored(item)) {
            session.setNext(row, changed.plan)
        }
    }

    /// Makes `change` in `animation`, the sheet's height with it; at once with Reduce Motion.
    private func animate(_ animation: Animation, _ change: () -> Void) {
        motion = animation
        withAnimation(reduceMotion ? nil : animation, change)
    }
}
