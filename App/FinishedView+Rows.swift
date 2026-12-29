import DesignSystem
import SwiftUI
import WorkoutStore

/// The rows of a finished workout's list, and the sheets they open.
extension FinishedView {
    /// `plan`, the workout's own row it comes from, right after Finish.
    func row(
        _ item: FinishedItem,
        isDone: Bool,
        plan: WorkoutExercise?,
        _ change: Change?,
    ) -> some View {
        let opens = item.logged.sets(locale: locale).contains { !$0.editable.isEmpty }
        return FinishedRow(
            item.name,
            line: FinishedLine(
                planned: plan.flatMap { detail($0.detailParts(locale: locale)) },
                done: detail(item.logged.doneParts(locale: locale)) ?? "",
                note: change?.sinceText(locale: locale),
                spoken: item.logged.spoken(change: change, locale: locale),
            ),
            isDone: isDone,
            open: opens ? { opened = Opened(id: item.id) } : nil,
        )
    }

    /// `parts` as the workout's own list has them, "3 × 5 reps · 45 lb".
    private func detail(_ parts: [String]) -> String? {
        RowLabel.detailText(parts, stacked: dynamicTypeSize.isAccessibilitySize)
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
