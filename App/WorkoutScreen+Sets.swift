import DesignSystem
import Session
import SwiftUI
import WorkoutStore

/// The current exercise's sets one by one: its line's labels, its figures at the set's own
/// numbers, and the set's sheet a tap on either opens.
extension WorkoutScreen {
    /// The set the phase marks done on its own row, once drawn so (`markDrawn`): its own value,
    /// set on a rest's swap after the phase, in the tap's plain transaction, has the mark.
    var markedSet: PlannedSet? {
        phase.marked.flatMap {
            DrawnMark(set: $0, run: session.workoutSession?.id) == markDrawn ? $0 : nil
        }
    }

    /// A set drawn marked done, and the workout run it was logged in.
    struct DrawnMark: Equatable {
        let set: PlannedSet
        let run: WorkoutSession.ID?
    }

    /// The current exercise on `set` at the set's own numbers (`LiveWorkout.numbers(of:)`), its
    /// reps or distance and its weight each opening the set's sheet, and its sets as its line
    /// labels them, `resting` while a rest between its sets has the figures' place.
    func setFocus(of item: WorkoutExercise, on set: PlannedSet, resting: Bool) -> RowFocus {
        // Read once: each read builds the workout as drawn.
        let shown = shown
        let inRounds = shown?.workout.goesInRounds(item.id) ?? false
        var focus = item.at(set, in: shown).focus(on: set, inRounds: inRounds, locale: locale)
        // Each figure opens the part its sheet steps, in the same order; a timed set's number is
        // its count, nothing to tap.
        if !item.plan.target.isTime, let parts = shown?.sheetParts(of: set),
           let row = shown?.sheetRow(of: set)
        {
            focus.figures = focus.figures.enumerated().map { index, figure in
                let part = parts.dropFirst(index).first
                return .init(
                    number: figure.number,
                    unit: figure.unit,
                    opens: part != nil,
                    spoken: part.map { row.spokenValue(of: $0, locale: locale) } ?? "",
                )
            }
        }
        // A set marked done reads as logged on its own row, which stays current
        // (`LiveWorkoutPhase.marked`): its bar and label purple, no bar green.
        let marks = markedSet?.row == item.id
        focus.sets = setMarks(
            of: item,
            in: marks ? live : shown,
            inRounds: inRounds,
            resting: resting,
        )
        if marks {
            focus.isOnSet = false
            focus.place.isDone = true
        }
        return focus
    }

    /// The current exercise's sets as its line labels them (`SetLine`).
    func setMarks(
        of item: WorkoutExercise,
        in shown: LiveWorkout?,
        inRounds: Bool,
        resting: Bool,
    ) -> [SetMark] {
        let word = WorkoutExercise.progressWord(inRounds: inRounds)
        return (shown?.line(of: item.id) ?? []).map { line in
            let label = line.label(resting: resting, locale: locale)
            let state: SetMark.State = switch line.state {
            case .logged: .logged
            case .current: .current
            case .toCome: .toCome
            }
            let name = "\(word) \(line.round.localized(locale))"
            return SetMark(
                full: label.full,
                short: label.short,
                state: state,
                opens: line.set != nil,
                isSide: label.isSide,
                spoken: "\(name), \(line.spoken(resting: resting, locale: locale))",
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

    /// Opens the set a tap landed on, as drawn: while a set just logged is held on screen
    /// (`heldSet`), its figures and label are that set's, not the next one's.
    private func openSet(_ target: SetTargets, of id: WorkoutExercise.ID) {
        closeHeartRate()
        guard !isMovingOn, let shown else { return }
        let set: PlannedSet?
        switch target {
        case let .set(index): set = shown.line(of: id).dropFirst(index).first?.set
        case .figure: set = shown.currentSet.flatMap { $0.row == id ? $0 : nil }
        case .note:
            // Not a set's: the exercise's own sheet, its note being written.
            session.openRowSheet(RowSheet(id: id, editsNote: true))
            return
        }
        guard let set else { return }
        let parts = shown.sheetParts(of: set)
        let index = if case let .figure(index) = target {
            index
        } else {
            0
        }
        guard let part = parts.dropFirst(index).first else { return }
        session.openRowSheet(RowSheet(id: id, set: session.opening(set, on: part)))
    }

    /// A row's sheet: a set's own where it opened one, else the exercise's; of one in parts, for a
    /// part with nothing left to do, its sets alone (`WorkoutParts.planned(by:)`).
    @ViewBuilder
    func rowSheet(_ opened: RowSheet) -> some View {
        if let opening = opened.set {
            setSheet(opening)
        } else if let row = planned(by: opened.id) {
            exerciseSheet(opened, of: row)
        } else if let item = listed.exercises.first(where: { $0.id == opened.id }) {
            FittingSheet(title: item.exercise.name) { sheetSets(of: item) }
        }
    }

    /// The row whose plan the sheet of `id`, a shown one, edits (`WorkoutParts.planned(by:)`).
    private func planned(by id: WorkoutExercise.ID) -> WorkoutExercise.ID? {
        session.parts.map { $0.planned(by: id) } ?? id
    }

    /// `side` of the set `opening` holds for its sheet to step, at its own numbers: as its row's
    /// exercise, or, done before a swap, as the one it was done as; nil where that one has been
    /// deleted. Each read and change finds the set where it is shown then.
    private func editable(
        _ side: Side?,
        of opening: SetOpening,
        in item: WorkoutExercise,
    ) -> SetSheet.Editable? {
        let place = {
            let set = session.set(of: opening)
            return PlannedSet(row: set.row, round: set.round, side: side)
        }
        let set = place()
        guard live?.doneAsAnother(set) != nil else {
            return SetSheet.Editable(
                id: set,
                item: Binding {
                    live?.sheetRow(of: place()) ?? item
                } set: { changed in
                    let numbers = changed.plannedNumbers(round: place().round)
                    session.change(opening, side: side, to: numbers)
                },
                parts: live?.sheetParts(of: set) ?? [],
            )
        }
        return live?.editableAsDone(set, in: session.exercises).map { done in
            SetSheet.Editable(
                id: set,
                item: Binding {
                    live?.editableAsDone(place(), in: session.exercises)?.row ?? done.row
                } set: { changed in
                    session.change(opening, side: side, to: changed.plannedNumbers(round: 1))
                },
                parts: done.parts,
            )
        }
    }

    /// A set's own sheet: its reps or time and its weight, at the set's own numbers, or each of
    /// its sides', each change sent for that set or side alone, the row's plan untouched.
    @ViewBuilder
    func setSheet(_ opening: SetOpening) -> some View {
        let set = session.set(of: opening)
        if let item = listed.exercises.first(where: { $0.id == set.row }) {
            let place = item.place(
                set: set.round,
                inRounds: listed.goesInRounds(item.id),
                locale: locale,
            )
            SetSheet(
                title: place.text,
                sets: (live?.setsToStep(in: set) ?? []).compactMap {
                    editable($0.side, of: opening, in: item)
                },
                plan: planned(by: item.id) == nil ? nil
                    : item.plannedNumbers(round: set.round).planText(locale: locale),
                opensOn: (set, opening.part),
                unlogOffer: live?.unlogOffer(for: set),
                onUnlog: unlog,
            )
        }
    }
}
