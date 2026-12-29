import DesignSystem
import SwiftUI
import WorkoutStore

/// The rows of a finished workout's list, and the sheets they open.
extension FinishedView {
    /// Each exercise done, and `workout`'s own rows, for the page to turn into or come from; an
    /// exercise in both is one row. Right after Finish, those are the exercises just done, their
    /// nodes purple already.
    func rows(
        _ items: [FinishedItem],
        over workout: Workout?,
        isFromFinish: Bool,
    ) -> (done: FinishedRows<Row>, plan: FinishedRows<Row>?) {
        let keys = workout.map { items.keys(of: $0) } ?? [:]
        let plans = Dictionary(uniqueKeysWithValues: (workout?.exercises ?? []).compactMap { row in
            keys[row.id].map { ($0, row) }
        })
        let done = FinishedRows(
            items.map { Row(id: $0.id, done: $0, plan: plans[$0.id]) },
            links: Set(items.filter(\.joinsNext).map(\.id)),
        )
        let plan = workout.map { workout in
            FinishedRows(
                workout.exercises.compactMap { row in
                    keys[row.id].map { key in
                        Row(id: key, done: items.first { $0.id == key }, plan: row)
                    }
                },
                links: Set(workout.joinedToNext.compactMap { keys[$0] }),
                doneOnce: Set(workout.doneOnce.compactMap { keys[$0] }),
                done: isFromFinish ? nil : [],
            )
        }
        return (done, plan)
    }

    func row(
        _ row: Row,
        isDone: Bool,
        isFromFinish: Bool,
        _ change: Change?,
    ) -> some View {
        let opens = row.done?.logged.sets(locale: locale)
            .contains { !$0.editable.isEmpty } == true
        let name = isDone ? row.done?.name : row.plan?.exercise.name
        return FinishedRow(
            name ?? row.done?.name ?? row.plan?.exercise.name ?? "",
            line: FinishedLine(
                planned: row.plan.flatMap { detail($0.detailParts(locale: locale)) },
                done: row.done.flatMap { detail($0.logged.doneParts(locale: locale)) },
                note: row.done == nil ? nil : change?.sinceText(locale: locale),
                spoken: row.done?.logged.spoken(change: change, locale: locale) ?? "",
            ),
            isDone: isDone,
            isFromFinish: isFromFinish,
            open: opens ? { opened = Opened(id: row.id) } : nil,
        )
    }

    /// `parts`, "3 × 5 reps" and "45 lb", as the workout's own list has them.
    private func detail(_ parts: [String]) -> String? {
        SpacedParts.text(parts, stacked: dynamicTypeSize.isAccessibilitySize)
    }

    /// An exercise's sets, one alone opening at once.
    @ViewBuilder
    func sheet(_ opened: Opened, of items: [FinishedItem]) -> some View {
        if let item = items.first(where: { $0.id == opened.id }) {
            let sets = item.logged.sets(locale: locale)
            if sets.count == 1 {
                FinishedSetSheet(name: item.name, set: sets[0], correct: correct)
            } else {
                FittingSheet(title: item.name) { DoneSets(item: item, correct: correct) }
            }
        }
    }

    private func correct(_ set: PlannedSet, to numbers: SetNumbers) {
        session.correct(set, to: numbers, in: id)
    }
}

extension Change {
    /// "up 10 lb from last time", what went up in green; "Same as last time"; nil for `.changed`.
    fileprivate func sinceText(locale: Locale) -> AttributedString? {
        guard let note = note(locale: locale) else {
            return spokenText(locale: locale).map { AttributedString($0) }
        }
        var moved = AttributedString.monoNumbers(note, font: .ppRowDetailNumber)
        if case .up = self {
            moved.foregroundColor = .pp(.accentThin)
        }
        return moved + AttributedString(" from last time")
    }
}
