import DesignSystem
import Session
import SwiftUI
import WorkoutStore

/// The current exercise's sets one by one: its line's labels, its figures at the set's own
/// numbers, and the set's sheet a tap on either opens.
extension WorkoutScreen {
    /// The current exercise on `set` at the set's own numbers (`LiveWorkout.numbers(of:)`), its
    /// reps and weight each opening the set's sheet, and its sets as its line labels them.
    func setFocus(of item: WorkoutExercise, on set: PlannedSet) -> RowFocus {
        let inSuperset = workout.isInSuperset(item.id)
        var focus = item.at(shown?.numbers(of: set))
            .focus(on: set, inSuperset: inSuperset, locale: locale)
        // A timed set's number is its count, nothing to tap.
        if case .reps = item.plan.target {
            focus.figures = focus.figures
                .map { .init(number: $0.number, unit: $0.unit, opens: true) }
        }
        focus.sets = setMarks(of: item, inSuperset: inSuperset)
        return focus
    }

    /// The current exercise's sets as its line labels them (`SetLine`), from `shown`.
    private func setMarks(of item: WorkoutExercise, inSuperset: Bool) -> [SetMark] {
        let word = WorkoutExercise.progressWord(inSuperset: inSuperset)
        return (shown?.line(of: item.id) ?? []).map { line in
            let label = line.numbers.lineLabel(locale: locale)
            let state: SetMark.State = switch line.state {
            case .logged: .logged
            case .current: .current
            case .toCome: .toCome
            }
            return SetMark(
                full: label.full,
                short: label.short,
                name: "\(word) \(line.round.formatted(.number.locale(locale)))",
                state: state,
                opens: line.set != nil,
            )
        }
    }

    /// What a tap on the current exercise's line or figures opens, while a workout runs and
    /// nothing moves on; nil for none, where its row's own tap opens the exercise's sheet.
    func setOpener(
        for item: WorkoutExercise.ID,
        current: WorkoutExercise.ID?,
    ) -> SetOpener? {
        guard item == current, session.workoutSession != nil else { return nil }
        return SetOpener(row: item) { target in openSet(target, of: item) }
    }

    private func openSet(_ target: SetTargets, of id: WorkoutExercise.ID) {
        guard !isMovingOn, let live else { return }
        let opening: SetOpening? = switch target {
        case let .set(index):
            live.line(of: id).dropFirst(index).first?.set.map { set in
                SetOpening(set: set, part: sheetParts(of: set, in: live).first ?? .target)
            }
        case let .figure(index):
            live.currentSet.flatMap { $0.row == id ? $0 : nil }
                .map { SetOpening(set: $0, part: index == 0 ? .target : .weight) }
        }
        guard let opening else { return }
        session.openRowSheet(RowSheet(id: id, set: opening))
    }

    /// What a set's sheet steps: its reps or time, and its weight where its row holds one; a
    /// timed set not yet logged, its weight alone, since its count gives its time.
    private func sheetParts(of set: PlannedSet, in live: LiveWorkout) -> [PlanPart] {
        guard let row = live.workout.exercises.first(where: { $0.id == set.row }) else { return [] }
        let isLogged = live.workoutSession.sets.contains { $0.planned == set }
        let target: [PlanPart] = row.plan.target.isTime && !isLogged ? [] : [.target]
        return target + (row.plan.weight == nil ? [] : [.weight])
    }

    /// A row's sheet: a set's own where it opened one, else the exercise's.
    @ViewBuilder
    func rowSheet(_ opened: RowSheet) -> some View {
        if opened.set != nil {
            setSheet(opened)
        } else {
            exerciseSheet(opened)
        }
    }

    /// A set's own sheet: its reps or time and its weight, at the set's own numbers, each change
    /// sent for that set alone, the row's plan untouched.
    @ViewBuilder
    func setSheet(_ opened: RowSheet) -> some View {
        if let opening = opened.set,
           let item = workout.exercises.first(where: { $0.id == opened.id })
        {
            let place = item.place(
                set: opening.set.round,
                inSuperset: workout.isInSuperset(item.id),
                locale: locale,
            )
            SetSheet(
                item: Binding {
                    item.at(live?.numbers(of: opening.set))
                } set: { changed in
                    session.change(opening.set, to: changed.plannedNumbers)
                },
                title: place.text,
                parts: live.map { sheetParts(of: opening.set, in: $0) } ?? [],
                plan: item.plannedNumbers.planText(locale: locale),
                opensOn: opening.part,
            )
        }
    }
}
