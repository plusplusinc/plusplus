import DesignSystem
import SwiftUI
import WorkoutStore

/// The rows of a finished workout's list, and the sheets they open.
extension FinishedView {
    /// Each exercise done, and `workout`'s own rows, for the page to turn into or come from; an
    /// exercise in both is one row.
    func rows(
        _ items: [FinishedItem],
        over workout: Workout?,
    ) -> (done: FinishedRows<Row>, plan: FinishedRows<Row>?) {
        let keys = workout.map { items.keys(of: $0) } ?? [:]
        let plans = Dictionary(uniqueKeysWithValues: (workout?.exercises ?? []).compactMap { row in
            keys[row.id].map { ($0, row) }
        })
        let done = FinishedRows(
            items.map { Row(id: $0.id, done: $0, plan: plans[$0.id]) },
            links: Set(items.filter(\.joinsNext).map(\.id)),
            cards: items.sections.map { section in
                RailCard(
                    id: section.id,
                    rows: items.filter { $0.section?.id == section.id }.map(\.id),
                )
            },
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
                done: [],
                cards: workout.sections.map { section in
                    RailCard(
                        id: section.id,
                        rows: workout.rows(in: section.id).compactMap { keys[$0.id] },
                    )
                },
            )
        }
        return (done, plan)
    }

    /// Each section's name, as it was that day, or as the workout has it now: a card of the
    /// workout's own shows what it does there, for the page to turn into.
    func cardViews(
        _ items: [FinishedItem],
        over workout: Workout?,
        isDone: Bool,
    ) -> RailCardViews<SectionHead, AddExerciseRow> {
        let names = Dictionary(
            (isDone ? items.sections : workout?.sections ?? []).map { ($0.id, $0.name) },
        ) { one, _ in one }
        return RailCardViews(hidesEmpty: isDone) { id in
            SectionHead(id, name: names[id] ?? "", isEditable: !isDone)
        } empty: { _ in
            AddExerciseRow { }
        }
    }

    func row(_ row: Row, isDone: Bool) -> some View {
        // Of one since deleted, no set can be put right, and its cues and comments went with it.
        let exercise = row.done?.logged.exercise?.id
        let name = isDone ? row.done?.name : row.plan?.exercise.name
        return FinishedRow(
            name ?? row.done?.name ?? row.plan?.exercise.name ?? "",
            line: FinishedLine(
                planned: row.plan.flatMap { detail($0.detailParts(locale: locale)) },
                done: row.done.flatMap { detail($0.logged.doneParts(locale: locale)) },
                spoken: row.done?.logged.spoken(locale: locale) ?? "",
            ),
            isDone: isDone,
            open: exercise.map { exercise in
                {
                    opened = Opened(id: row.id)
                    // From the tap rather than the sheet, so they are there as it rises.
                    Task { await session.readComments(on: exercise) }
                }
            },
        )
    }

    /// `parts`, "3 × 5 reps" and "45 lb", as the workout's own list has them.
    private func detail(_ parts: [String]) -> String? {
        SpacedParts.text(parts, stacked: dynamicTypeSize.isAccessibilitySize)
    }

    @ViewBuilder
    func sheet(_ opened: Opened, of items: [FinishedItem]) -> some View {
        if let item = items.first(where: { $0.id == opened.id }) {
            FinishedExerciseSheet(item: item, finished: id, session: session)
        }
    }
}
