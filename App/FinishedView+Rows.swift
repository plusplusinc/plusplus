import DesignSystem
import Session
import SwiftUI
import WorkoutStore

/// The rows of a finished workout's list, and the sheets they open.
extension FinishedView {
    func row(
        _ item: FinishedItem,
        _ state: FinishedRowState,
        _ finished: FinishedWorkout?,
        _ change: Change?,
    ) -> some View {
        FinishedRow(
            item.name,
            line: line(of: item, finished, change),
            state: state,
        ) {
            VStack(alignment: .leading, spacing: Spacing.lg) {
                if let logged = item.logged {
                    VStack(alignment: .leading, spacing: Spacing.sm) {
                        sets(
                            of: logged,
                            in: item,
                            isOpen: state.isOpen,
                            showsPlan: finished != nil,
                        )
                        planned(logged, item, finished).map(PlannedLine.init)
                    }
                    if let finished {
                        next(item.id.row, finished, in: state)
                    } else if let since = change?.sinceText(locale: locale) {
                        Text(since)
                            .font(.ppRowDetail)
                            .foregroundStyle(.pp(.textSecondary))
                    }
                }
            }
            // As far from the next row as the parts are from each other.
            .padding(.bottom, Spacing.md)
        }
    }

    /// What the workout had for `item`, "3 × 5 reps · 45 lb".
    private func plan(of item: FinishedItem, _ finished: FinishedWorkout?) -> String? {
        finished?.workout.exercises.first { $0.id == item.id.row }
            .flatMap {
                RowLabel.detailText(
                    $0.detailParts(locale: locale),
                    stacked: dynamicTypeSize.isAccessibilitySize,
                )
            }
    }

    /// The plan, to say under the sets where any went otherwise; nil where they all went to it.
    private func planned(
        _ logged: LoggedExercise,
        _ item: FinishedItem,
        _ finished: FinishedWorkout?,
    ) -> String? {
        let differs = item.setsPlanned != nil
            || logged.sets(locale: locale).contains { $0.isMore || $0.isLess }
        return differs ? plan(of: item, finished) : nil
    }

    /// A closed row's line: what was done, and trailing, what next time asks for once that has
    /// changed, or in Log how it moved.
    private func line(
        of item: FinishedItem,
        _ finished: FinishedWorkout?,
        _ change: Change?,
    ) -> FinishedLine {
        let planned = plan(of: item, finished)
        guard let logged = item.logged else {
            return FinishedLine(
                planned: planned,
                done: "Not done",
                isDone: false,
                spoken: "\(item.name). Not done",
            )
        }
        let next = finished?.nextText(of: item.id.row, locale: locale)
        let moved = change?.note(locale: locale)
        let spoken = [
            logged.spoken(
                change: change,
                showsPlan: finished != nil,
                plannedSets: item.setsPlanned,
                locale: locale,
            ),
            next.map { "Next time \($0.spoken)" },
        ]
        return FinishedLine(
            planned: planned,
            done: RowLabel.detailText(
                logged.doneParts(plannedSets: item.setsPlanned, locale: locale),
                stacked: dynamicTypeSize.isAccessibilitySize,
            ) ?? "",
            standing: finished == nil ? .same : PlanStanding(item.standing),
            note: next.map { .init("next \($0.text)", .next) }
                ?? moved.map { .init($0.text, $0.against == .more ? .up : .quiet) },
            spoken: spoken.compactMap(\.self).joined(separator: ". "),
        )
    }

    private func sets(
        of logged: LoggedExercise,
        in item: FinishedItem,
        isOpen: Bool,
        showsPlan: Bool,
    ) -> some View {
        let sets = logged.sets(locale: locale)
        // A set never done has a bar and nothing to say under it.
        let undone = SetMark(full: "", short: "", state: .toCome, opens: false)
        let left = max((item.setsPlanned ?? 0) - sets.count, 0)
        return FinishedSets(
            sets.map { set in
                SetMark(
                    full: set.label.full,
                    short: set.label.short,
                    state: .logged,
                    opens: !set.editable.isEmpty,
                    standing: !showsPlan || set.isMore == set.isLess ? .same
                        : set.isMore ? .more : .less,
                    spoken: set.spoken + (showsPlan ? set.spokenPlan : ""),
                )
            } + Array(repeating: undone, count: left),
            isPerSide: logged.isPerSide,
            halves: Set(sets.indices.filter { sets[$0].isOneSide }),
        )
        .environment(\.openSet, isOpen ? SetOpener(row: item.id.row) { target in
            if case let .set(index) = target {
                opened = .set(item.id, index)
            }
        } : nil)
    }

    @ViewBuilder
    private func next(
        _ row: WorkoutExercise.ID,
        _ finished: FinishedWorkout,
        in state: FinishedRowState,
    ) -> some View {
        let figures = finished.nextFigures(of: row, locale: locale)
        if let item = finished.next.exercises.first(where: { $0.id == row }), !figures.isEmpty {
            VStack(alignment: .leading, spacing: Spacing.sm) {
                NextTimeHeading()
                if let sets = finished.nextSets(of: row, locale: locale) {
                    NextSets(sets) { opened = .next(row, .sets) }
                        .comesLast(inRow: state)
                }
                StepFigures(
                    figures.enumerated().map { index, figure in
                        StepFigure(
                            id: index,
                            number: figure.number,
                            unit: figure.unit,
                            was: figure.was,
                            spoken: figure.spoken,
                            canGoUp: item.canStepEverySet(figure.part, by: .up),
                            canGoDown: item.canStepEverySet(figure.part, by: .down),
                        )
                    },
                    step: { index, isUp in
                        // Read afresh: a held chevron's step can follow another before a redraw.
                        guard var item = session.finished?.next.exercises.first(where: {
                            $0.id == row
                        }) else { return }
                        item.stepEverySet(figures[index].part, by: isUp ? .up : .down)
                        session.setNext(row, item.plan)
                    },
                    open: { opened = .next(row, figures[$0].part) },
                )
                .comesLast(inRow: state)
            }
        }
    }

    @ViewBuilder
    func sheet(_ opened: Opened, of items: [FinishedItem]) -> some View {
        switch opened {
        case let .set(id, index):
            if let item = items.first(where: { $0.id == id }), let logged = item.logged,
               let set = logged.sets(locale: locale).dropFirst(index).first
            {
                FinishedSetSheet(name: item.name, set: set, correct: correct)
            }
        case let .next(row, part):
            if let finished,
               let item = finished.next.exercises.first(where: { $0.id == row })
            {
                NextTimeSheet(session: session, finished: finished, row: item, opensOn: part)
            }
        }
    }

    private func correct(_ set: PlannedSet, to numbers: SetNumbers) {
        switch place {
        case .afterFinish: session.correct(set, to: numbers)
        case .log: session.correct(set, to: numbers, inLog: id)
        }
    }
}

extension PlanStanding {
    fileprivate init(_ standing: AgainstPlan?) {
        self = switch standing {
        case .more: .more
        case .less: .less
        case .same, nil: .same
        }
    }
}

extension Change {
    /// "up 10 lb from last time", what went up in green; "Same as last time"; nil for `.changed`.
    fileprivate func sinceText(locale: Locale) -> AttributedString? {
        guard let note = note(locale: locale) else {
            return spokenText(locale: locale).map { AttributedString($0) }
        }
        var moved = AttributedString.monoNumbers(note.text, font: .ppRowDetailNumber)
        if note.against == .more {
            moved.foregroundColor = .pp(.accentThin)
        }
        return moved + AttributedString(" from last time")
    }
}
