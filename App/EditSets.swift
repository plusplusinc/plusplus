import DesignSystem
import SwiftUI
import WorkoutStore

/// The sets of an exercise of a finished workout, to put right, in its sheet
/// (`FinishedExerciseSheet`): a card for each number they have, "Reps" and "Weight", with a line
/// for each set (`SetLinesCard`). A change is kept as it is made, a ruler's drag as it lifts and
/// as it comes to rest.
///
/// Where sets were done one side at a time, "Left" and "Right" over the cards pick whose numbers
/// both show; a set done whole is under either.
struct EditSets: View {
    let sets: [ReviewedSet]
    /// Every set, or side of one, as stored when asked.
    let stored: () -> [EditableSet]
    let correct: (EditableSet) -> Void

    @State private var side = Side.left
    @State private var hold = RulerHold<[EditableSet]>()
    @Environment(\.locale) private var locale
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    /// A set's line: its number in the exercise, and the set or its side.
    private struct Line {
        let number: Int
        let set: EditableSet
    }

    var body: some View {
        let held = hold.sets(over: sets.flatMap(\.editable))
        let lines = lines(of: held)
        VStack(spacing: Spacing.sm) {
            if hasSides {
                SideChoice(
                    Side.allCases.map { .init(id: $0, name: $0.text) },
                    picked: side,
                ) { side in
                    withAnimation(reduceMotion ? nil : .quickChange) { self.side = side }
                }
            }
            VStack(spacing: Spacing.sm) {
                ForEach([PlanPart.target, .weight], id: \.self) { part in
                    card(part, lines.filter { $0.set.parts.contains(part) })
                }
            }
            // Each side's own, so a ruler still coasting lands on the side it was moved on.
            .id(hasSides ? side : nil)
            .transition(.identity)
        }
        .onChange(of: sets) { hold.landed() }
        // Swiped down while a ruler coasts: what it showed last is kept.
        .onDisappear { rulerMoved(.resting) }
    }

    private var hasSides: Bool {
        Set(sets.flatMap(\.editable).compactMap(\.id.side)).count > 1
    }

    private func lines(of held: [EditableSet]) -> [Line] {
        sets.enumerated().compactMap { index, set in
            let ids = set.editable.map(\.id)
            return held.first { held in
                ids.contains(held.id) && (!hasSides || held.id.side == nil || held.id.side == side)
            }
            .map { Line(number: index + 1, set: $0) }
        }
    }

    @ViewBuilder
    private func card(_ part: PlanPart, _ lines: [Line]) -> some View {
        if let first = lines.first?.set.row {
            SetLinesCard(
                label: first.label(of: part),
                isTime: part == .target && first.plan.target.isTime,
                lines: lines.enumerated().map { index, line in
                    let row = line.set.row
                    return SetSteps.Line(
                        id: index + 1,
                        name: "Set \(line.number.formatted(.number.locale(locale)))",
                        value: row.lineValue(of: part, round: 1, dialed: true, locale: locale),
                        number: row.amount(of: part),
                        spokenValue: row.spokenValue(of: part, locale: locale),
                        canDecrease: row.canStep(part, by: .down),
                        canIncrease: row.canStep(part, by: .up),
                        ruler: row.ruler(of: part, locale: locale) { amount in
                            change(line.set.id) { $0.set(part, to: amount) }
                        }?
                            .onMotionChange(rulerMoved),
                    )
                },
                onStep: { index, key in
                    change(lines[index - 1].set.id) { $0.step(part, by: StepDirection(key)) }
                },
            )
        }
    }

    private func change(_ id: EditableSet.ID, _ change: (inout WorkoutExercise) -> Void) {
        let stored = stored()
        var sets = hold.sets(over: stored)
        guard let index = sets.firstIndex(where: { $0.id == id }) else { return }
        change(&sets[index].row)
        if let changed = hold.change(sets, stored: hold.current(stored)) {
            write(changed, over: stored)
        }
    }

    private func rulerMoved(_ motion: RulerMotion) {
        let stored = stored()
        if let changed = hold.move(motion, over: stored) {
            write(changed, over: stored)
        }
    }

    private func write(_ sets: [EditableSet], over stored: [EditableSet]) {
        for (set, stored) in zip(sets, stored) where set != stored {
            correct(set)
        }
    }
}

/// Sets held while a ruler moves, as an exercise's row is (`RulerHold<WorkoutExercise>`).
extension RulerHold<[EditableSet]> {
    fileprivate func sets(over stored: [EditableSet]) -> [EditableSet] {
        let current = current(stored)
        return edit.map { current.merging($0.to, since: $0.from) } ?? current
    }

    fileprivate mutating func move(
        _ motion: RulerMotion,
        over stored: [EditableSet],
    ) -> [EditableSet]? {
        let before = current(stored)
        guard let edit = move(motion) else { return nil }
        let sets = before.merging(edit.to, since: edit.from)
        guard sets != before else { return nil }
        wrote(sets, over: stored)
        return sets
    }
}
