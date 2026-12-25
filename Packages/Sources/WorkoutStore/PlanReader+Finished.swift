import Foundation

// The drafts made workouts.

extension PlanReader {
    func finished() -> PastedPlan {
        // One weight that names its unit speaks for those that don't.
        let units = workouts.flatMap(\.rows).compactMap(\.reading.unit)
        let unit = units.first ?? appUnit
        var isAssumed = false
        let read = workouts.filter { !$0.rows.isEmpty }.map { draft in
            var rows = draft.rows.map { row in
                var row = row
                row.rest = row.rest ?? (row.superset == nil ? draft.rest : nil)
                var builder = RowBuilder(row, names: names, unit: unit)
                let built = builder.row()
                isAssumed = isAssumed || builder.usesAssumedUnit
                return built
            }
            Self.formSupersets(draft, &rows)
            return PastedWorkout(name: draft.name, rows: rows)
        }
        return PastedPlan(
            workouts: read,
            leftOut: leftOut,
            assumedUnit: isAssumed && units.isEmpty ? unit : nil,
        )
    }

    /// Joins the rows drafted as supersets, by the rules the app holds them to: next to each
    /// other, one round count, one rest.
    static func formSupersets(_ draft: DraftWorkout, _ rows: inout [PastedRow]) {
        var start = 0
        while start < rows.count {
            var end = start + 1
            let id = draft.rows[start].superset
            while id != nil, end < rows.count, draft.rows[end].superset == id {
                end += 1
            }
            if end - start > 1 {
                join(Array(start ..< end), draft, &rows)
            } else if let rest = draft.rest, draft.rows[start].rest == nil {
                rows[start].row.plan.rest = .byHand(seconds: rest)
            }
            start = end
        }
    }

    static func join(_ run: [Int], _ draft: DraftWorkout, _ rows: inout [PastedRow]) {
        let written = run.filter { draft.rows[$0].reading.sets != nil }
        let rounds = rows[written.first ?? run[0]].row.plan.sets
        for row in run where rows[row].row.plan.sets != rounds {
            if written.contains(row) {
                rows[row].notices.append(.sharedSets(said: rows[row].row.plan.sets))
            }
        }
        for row in run where draft.rows[row].reading.sets == nil {
            rows[row].notices.removeAll { $0 == .oneSet }
        }
        let rest = run.reversed().lazy.compactMap { draft.rows[$0].rest }.first ?? draft.rest
        var exercises = rows.map(\.row)
        exercises.formSuperset(
            UUID(),
            at: run,
            rounds: rounds,
            rest: rest.map { .byHand(seconds: $0.clamped(to: PlanLimits.rest)) } ?? .neverSet,
        )
        for row in run {
            // The rest is the superset's; each row's own goes back to following its target.
            exercises[row].plan.rest = .neverSet
            rows[row].row = exercises[row]
        }
    }
}
