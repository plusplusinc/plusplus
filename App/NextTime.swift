import DesignSystem
import Session
import SwiftUI
import WorkoutStore

/// What an exercise's plan asks for next time, right after a workout, in its sheet
/// (`FinishedExerciseSheet`): the exercise sheet's own rows, one open at a time, there to change
/// whether or not it was done as planned; and under them, only where what was done differs from
/// the plan, a button that sets them to every set's numbers as done, and once they are, one that
/// goes back to the plan (`PlanOffer`). An exercise in the workout twice has each row's.
struct NextTime: View {
    let session: AppSession
    let finished: FinishedWorkout
    let exercise: Exercise.ID
    /// Makes a change in a motion its sheet grows along in.
    let animate: (Animation, () -> Void) -> Void

    private struct Opened: Equatable {
        let row: WorkoutExercise.ID
        let part: PlanPart
    }

    @State private var open: Opened?
    @Environment(\.locale) private var locale

    var body: some View {
        let differences = finished.differences(of: exercise, locale: locale)
        VStack(alignment: .leading, spacing: Spacing.lg) {
            ForEach(finished.rowsToSet(of: exercise), id: \.self) { row in
                VStack(alignment: .leading, spacing: 0) {
                    GroupLabel("Next time")
                    VStack(spacing: Spacing.sm) {
                        if let item = finished.next.exercises.first(where: { $0.id == row }) {
                            rows(item)
                        }
                        if let difference = differences.first(where: { $0.id == row }) {
                            // Set apart from the rows, as it changes them all.
                            offer(difference).padding(.top, Spacing.sm)
                        }
                    }
                }
            }
        }
    }

    private func offer(_ difference: PlanDifference) -> some View {
        let isDone = finished.preset(of: difference.id) == .done
        return PlanOffer(
            isDone ? "Go back to the plan" : "Use what you did",
            numbers: isDone ? difference.planned : difference.done,
        ) {
            // A row open may turn Variable, or back.
            animate(.roll) { session.adopt(difference.id, !isDone) }
        }
    }

    private func rows(_ item: WorkoutExercise) -> some View {
        let row = item.id
        return NextTimeRows(
            // Read afresh: a change can follow another before this redraws.
            item: Binding {
                session.finished?.next.exercises.first { $0.id == row } ?? item
            } set: { changed in
                session.setNext(row, changed.plan)
            },
            parts: finished.partsToSet(of: row),
            open: open.flatMap { $0.row == row ? $0.part : nil },
            partners: finished.workout.partnerNames(of: row),
            word: WorkoutExercise.progressWord(inRounds: finished.workout.goesInRounds(row)),
            onToggle: { part in
                let opened = Opened(row: row, part: part)
                animate(.tapChange) { open = open == opened ? nil : opened }
            },
            onVary: { change in animate(.roll, change) },
        )
    }
}

/// One row's numbers. A ruler's drag goes out at the lift and as it comes to rest, not on every
/// tick.
private struct NextTimeRows: View {
    @Binding var item: WorkoutExercise
    let parts: [PlanPart]
    let open: PlanPart?
    /// The names of the exercises in a superset with it, which share its rounds, or nil.
    let partners: String?
    let word: String
    let onToggle: (PlanPart) -> Void
    let onVary: (() -> Void) -> Void

    @State private var hold = RulerHold<WorkoutExercise>()
    @Environment(\.locale) private var locale

    var body: some View {
        VStack(spacing: Spacing.sm) {
            ForEach(parts, id: \.self) { part in
                let isRounds = part == .sets && partners != nil
                PlanValueRow(
                    item: held,
                    part: part,
                    label: isRounds ? "Rounds" : nil,
                    note: isRounds ? partners.map { "Shared with \($0)" } : nil,
                    spokenValue: isRounds ? item.value(of: part, locale: locale) : nil,
                    isOpen: open == part,
                    onToggle: { onToggle(part) },
                    onRulerMotion: rulerMoved,
                    bySet: .init(word: word, onVary: onVary),
                )
            }
        }
        .onChange(of: item) { hold.landed() }
        // Gone while a ruler coasts: what it showed last goes out.
        .onDisappear { rulerMoved(.resting) }
    }

    private var held: Binding<WorkoutExercise> {
        Binding { hold.row(over: item) } set: { changed in
            if let changed = hold.change(changed, stored: hold.current(item)) {
                item = changed
            }
        }
    }

    private func rulerMoved(_ motion: RulerMotion) {
        if let row = hold.move(motion, over: item) {
            item = row
        }
    }
}
