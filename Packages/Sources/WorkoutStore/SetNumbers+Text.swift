import Foundation

extension SetNumbers {
    /// A set's numbers as its label on the current exercise's line reads them: in full,
    /// "10×35", "10×27.5", "0:30×35", or reps or time alone, "10", "0:22", with no unit; the
    /// same both ways with no weight.
    public func lineLabel(locale: Locale = .current) -> (full: String, short: String) {
        let short = target.figureText(locale: locale)
        guard let weight else { return (short, short) }
        return ("\(short)×\(weight.number(locale: locale))", short)
    }

    /// The numbers for VoiceOver: "8 reps, 35 pounds".
    public func spoken(locale: Locale = .current) -> String {
        [target.spokenText(locale: locale), weight?.spokenText(locale: locale)]
            .compactMap(\.self).joined(separator: ", ")
    }

    /// The numbers as the set's sheet states its plan: "10 × 35 lb", "10 reps", "0:30".
    public func planText(locale: Locale = .current) -> String {
        guard let weight else { return target.text(locale: locale) }
        return "\(target.figureText(locale: locale)) × \(weight.text(locale: locale))"
    }
}

/// One set of an exercise as its line on the current exercise shows it.
public struct LineSet: Equatable, Sendable {
    public enum State: Equatable, Sendable {
        case logged
        case current
        case toCome
    }

    public var round: Int
    public var state: State
    /// As done once logged; else its own where changed; else its plan.
    public var numbers: SetNumbers
    /// What a tap on it opens: the set logged, or the one whose turn it is; nil for a set to
    /// come, a timed set not yet logged with no weight, or one done a side at a time, which
    /// opens nothing yet.
    public var set: PlannedSet?
}

extension LiveWorkout {
    /// `row`'s sets, one per round, in order, as its line shows them. Empty for a row gone.
    public func line(of row: WorkoutExercise.ID) -> [LineSet] {
        guard let item = workout.exercises.first(where: { $0.id == row }) else { return [] }
        let sides: [Side?] = item.exercise.isPerSide ? Side.allCases : [nil]
        let logged = workoutSession.sets.filter { $0.row == row }
        return (1 ... max(item.plan.sets, 1)).map { round in
            let sets = sides.map { PlannedSet(row: row, round: round, side: $0) }
            let done = sets.filter { set in logged.contains { $0.planned == set } }
            let state: LineSet.State = if done.count == sets.count {
                .logged
            } else if let currentSet, sets.contains(currentSet) {
                .current
            } else {
                .toCome
            }
            let shown = done.first ?? (state == .current ? currentSet : nil) ?? sets[0]
            // A timed set's time can't change before its log, so with no weight it has nothing
            // to open until then.
            let opensNothing = state == .current && item.plan.target.isTime
                && item.plan.weight == nil
            return LineSet(
                round: round,
                state: state,
                numbers: numbers(of: shown) ?? item.plannedNumbers,
                set: sides.count > 1 || state == .toCome || opensNothing ? nil : shown,
            )
        }
    }
}
