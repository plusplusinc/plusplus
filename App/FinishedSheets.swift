import DesignSystem
import Session
import SwiftUI
import WorkoutStore

/// A finished workout's exercise, opened from its row: its cues and comments as they are now,
/// then what was done, in the workout's own cards, its numbers purple: its reps, time, or
/// distance, and its weight, each one number for every set, Constant, or each set's own, Variable
/// (`LoggedValueRow`). An exercise's one set has its numbers alone. Those of an exercise since
/// deleted are there to read.
///
/// The checkmark keeps what was changed (`FittingSheet`), which until then is the sheet's own
/// (`SetsDraft`).
struct FinishedExerciseSheet: View {
    let item: FinishedItem
    /// The workout it was done in.
    let finished: WorkoutSession.ID
    let session: AppSession

    @State private var draft: SetsDraft
    @State private var open: PlanPart?
    @Environment(\.locale) private var locale
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    init(item: FinishedItem, finished: WorkoutSession.ID, session: AppSession) {
        self.item = item
        self.finished = finished
        self.session = session
        _draft = State(initialValue: SetsDraft(item.logged.sets))
    }

    var body: some View {
        let edits = draft.edits
        FittingSheet(
            title: item.name,
            confirming: .init(
                isChanged: !edits.isEmpty,
                question: draft.changedSets > 1
                    ? "Discard changes to these sets?" : "Discard changes to this set?",
            ) {
                for edit in edits {
                    session.correct(edit.id, to: edit.numbers, in: finished)
                }
            },
        ) {
            VStack(alignment: .leading, spacing: Spacing.sm) {
                words
                numbers
            }
        }
        // Not from the first layout, before the sheet has its width: a ruler then landed off its
        // value.
        .onAppear { open = .target }
        // One the Watch sent late.
        .onChange(of: item.logged) { draft.logged = item.logged.sets }
    }

    @ViewBuilder private var numbers: some View {
        ForEach(draft.parts, id: \.self) { part in
            LoggedValueRow(draft: $draft, part: part, isOpen: open == part) {
                withAnimation(reduceMotion ? nil : .tapChange) {
                    open = open == part ? nil : part
                }
            }
        }
        if draft.parts.isEmpty {
            VStack(spacing: 0) {
                ForEach(draft.loggedValues(locale: locale), id: \.label) { label, value in
                    InfoRow(label, value: value)
                }
            }
            .settingsCard()
        }
    }

    @ViewBuilder private var words: some View {
        if let exercise = item.logged.exercise {
            ExerciseWords(of: exercise, session: session, finished: finished)
        }
    }
}

/// One of a finished exercise's numbers across its sets, as its workout's row has it planned
/// (`PlanValueRow`): Constant, stepped for every set and side, or Variable, a line for each set.
/// Of an exercise done a side at a time, a set's name is the menu that gives its left and right
/// a number each. While it is open a value with a ruler keeps the ruler's shape.
private struct LoggedValueRow: View {
    @Binding var draft: SetsDraft
    let part: PlanPart
    let isOpen: Bool
    let onToggle: () -> Void

    @Environment(\.locale) private var locale
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        if let row = draft.constantRow(part) {
            let isVariable = draft.isVariable(part)
            let ruler = ruler(row) { amount in draft.changeAll(part) { $0.set(part, to: amount) } }
            ValueRow(
                label: row.label(of: part),
                value: value(of: row, dialed: isOpen && ruler != nil),
                number: row.amount(of: part),
                spokenValue: draft.spokenValue(of: part, locale: locale),
                isOpen: isOpen,
                isDone: true,
                canDecrease: !isVariable && row.canStep(part, by: .down),
                canIncrease: !isVariable && row.canStep(part, by: .up),
                onToggle: onToggle,
                onStep: { key in draft.changeAll(part) { $0.step(part, by: StepDirection(key)) } },
                ruler: ruler,
                sets: draft.canVary ? steps(row) : nil,
                accessory: EmptyView?.none,
                footer: EmptyView?.none,
            )
        }
    }

    /// As a row of a sheet turns Variable, slower than it opens (`ExerciseSheet`), or a set's
    /// sides apart: more of it moves.
    private func vary(_ change: () -> Void) {
        withAnimation(reduceMotion ? nil : .roll, change)
    }

    private func steps(_ row: WorkoutExercise) -> SetSteps {
        let isVariable = draft.isVariable(part)
        return SetSteps(
            label: row.label(of: part),
            isTime: part == .target && row.plan.target.isTime,
            isVariable: Binding { isVariable } set: { isOn in
                vary { draft.setVariable(isOn, part) }
            },
            lines: draft.logged.indices.map { set in
                .init(
                    id: set + 1,
                    name: "Set \((set + 1).formatted(.number.locale(locale)))",
                    numbers: isVariable ? numbers(of: set) : [number(row, of: nil)],
                    canSplit: isVariable && draft.canSplit(set, part),
                )
            },
            onStep: { set, side, key in
                change(isVariable ? .init(set: set - 1, side: side) : nil) {
                    $0.step(part, by: StepDirection(key))
                }
            },
            onSplit: draft.logged.contains { $0.sides.count > 1 } ? { set, isOn in
                vary { draft.setSplit(isOn, set - 1, part) }
            } : nil,
        )
    }

    private func numbers(of set: Int) -> [SetSteps.Number] {
        let isSplit = draft.isSplit(set, part)
        return (0 ..< (isSplit ? 2 : 1)).map { index in
            let place = SetsDraft.Place(set: set, side: index)
            let side = isSplit ? draft.logged[set].sides[index].id.side.map {
                SetSteps.Number.Side(letter: $0.initial, name: $0.rawValue)
            } : nil
            if let row = draft.row(part, at: place) {
                return number(row, of: place, side: side)
            }
            // Done, but not to be changed.
            if let value = draft.lineValue(of: part, at: place, locale: locale), !value.isEmpty {
                return .init(
                    side: side,
                    value: value,
                    number: 0,
                    spokenValue: value,
                    canDecrease: false,
                    canIncrease: false,
                )
            }
            return .init(notLogged: side)
        }
    }

    /// A line's number, `row` Constant at it; every set's with no `place`.
    private func number(
        _ row: WorkoutExercise,
        of place: SetsDraft.Place?,
        side: SetSteps.Number.Side? = nil,
    ) -> SetSteps.Number {
        .init(
            side: side,
            value: row.lineValue(of: part, round: 1, dialed: true, locale: locale),
            number: row.amount(of: part),
            spokenValue: row.spokenValue(of: part, locale: locale),
            canDecrease: row.canStep(part, by: .down),
            canIncrease: row.canStep(part, by: .up),
            ruler: ruler(row) { amount in change(place) { $0.set(part, to: amount) } },
        )
    }

    private func change(_ place: SetsDraft.Place?, by change: (inout WorkoutExercise) -> Void) {
        if let place {
            draft.change(part, at: place, by: change)
        } else {
            draft.changeAll(part, by: change)
        }
    }

    private func ruler(
        _ row: WorkoutExercise,
        set: @escaping (Double) -> Void,
    ) -> ValueRuler? {
        row.ruler(of: part, locale: locale, set: set)
    }

    private func value(of row: WorkoutExercise, dialed: Bool) -> RowValue {
        if !draft.isVariable(part),
           let time = row.timeParts(of: part, dialed: dialed, locale: locale)
        {
            return RowValue(time)
        }
        if let sides = draft.sidesValue(of: part, dialed: dialed, locale: locale) {
            return .sides(sides.map { .init(letter: $0.side.initial, value: $0.value) })
        }
        let value = draft.value(of: part, dialed: dialed, locale: locale)
        return RowValue(value.full, short: value.short)
    }
}
