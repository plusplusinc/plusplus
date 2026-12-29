import DesignSystem
import Session
import SwiftUI
import WorkoutStore

/// The rows of a finished workout's list, and the sheets they open.
extension FinishedView {
    func row(
        _ item: FinishedItem,
        isDone: Bool,
        _ finished: FinishedWorkout?,
        _ change: Change?,
    ) -> some View {
        let opens = item.logged?.sets(locale: locale).contains { !$0.editable.isEmpty } == true
            || finished?.next.exercises.contains { $0.id == item.id.row } == true
        return FinishedRow(
            item.name,
            line: line(of: item, finished, change),
            isDone: isDone,
            open: opens ? { opened = Opened(id: item.id) } : nil,
        )
    }

    /// What was done, over what next time asks for, or in Log how it moved.
    private func line(
        of item: FinishedItem,
        _ finished: FinishedWorkout?,
        _ change: Change?,
    ) -> FinishedLine {
        let next = finished?.next.exercises.first { $0.id == item.id.row }
        let note = next.flatMap(detail).map {
            FinishedLine.Note.next(
                $0,
                isChanged: finished?.nextText(of: item.id.row, locale: locale) != nil,
            )
        } ?? change?.sinceText(locale: locale).map { .since($0) }
        let planned = finished?.workout.exercises.first { $0.id == item.id.row }.flatMap(detail)
        let spokenNext = next.map { "Next time \($0.spokenDetail(locale: locale))" }
        guard let logged = item.logged else {
            return FinishedLine(
                planned: planned,
                done: "Not done",
                isDone: false,
                note: note,
                spoken: ["\(item.name). Not done", spokenNext].compactMap(\.self)
                    .joined(separator: ". "),
            )
        }
        let spoken = logged.spoken(
            change: change,
            showsPlan: finished != nil,
            plannedSets: item.setsPlanned,
            locale: locale,
        )
        let done = RowLabel.detailText(
            logged.doneParts(plannedSets: item.setsPlanned, locale: locale),
            stacked: dynamicTypeSize.isAccessibilitySize,
        ) ?? ""
        return FinishedLine(
            planned: planned,
            done: finished == nil ? done : "Did \(done)",
            standing: finished == nil ? .same : PlanStanding(item.standing),
            note: note,
            spoken: [spoken, spokenNext].compactMap(\.self).joined(separator: ". "),
        )
    }

    /// `row`'s plan as the workout's own list has it, "3 × 5 reps · 45 lb".
    private func detail(_ row: WorkoutExercise) -> String? {
        RowLabel.detailText(
            row.detailParts(locale: locale),
            stacked: dynamicTypeSize.isAccessibilitySize,
        )
    }

    /// Next time's numbers, with what was done under them; in Log, and for an exercise no longer
    /// in the workout, what was done alone, one set opening at once.
    @ViewBuilder
    func sheet(_ opened: Opened, of items: [FinishedItem]) -> some View {
        if let item = items.first(where: { $0.id == opened.id }) {
            let sets = item.logged?.sets(locale: locale) ?? []
            if place != .log, let finished,
               let row = finished.next.exercises.first(where: { $0.id == item.id.row })
            {
                NextTimeSheet(session: session, finished: finished, row: row) {
                    if !sets.isEmpty {
                        VStack(alignment: .leading, spacing: Spacing.sm) {
                            Text("What you did")
                                .font(.ppFigureCaption)
                                .foregroundStyle(.pp(.textSecondary))
                                .accessibilityAddTraits(.isHeader)
                            DoneSets(item: item, showsPlan: true, correct: correct)
                        }
                        .padding(.top, Spacing.sm)
                    }
                }
            } else if sets.count == 1 {
                FinishedSetSheet(name: item.name, set: sets[0], correct: correct)
            } else {
                FittingSheet(title: item.name, subtitle: "What you did") {
                    DoneSets(item: item, showsPlan: false, correct: correct)
                }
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
