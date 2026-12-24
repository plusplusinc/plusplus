import Foundation

extension SetNumbers {
    /// A set's numbers as its label on the current exercise's line reads them: in full,
    /// "10×35", "10×27.5", "0:30×35", or its target alone, "10", "0:22", "1.5", with no unit; the
    /// same both ways with no weight.
    public func lineLabel(locale: Locale = .current) -> (full: String, short: String) {
        let short = if case let .distance(distance) = target {
            distance.number(locale: locale)
        } else {
            target.figureText(locale: locale)
        }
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
        // Unbroken, as Log writes it, so the sentence never wraps at the ×.
        let figure = target.figureText(locale: locale)
        return "\(figure)\(noBreakSpace)×\(noBreakSpace)\(weight.text(locale: locale))"
    }
}

/// One set of an exercise as its line on the current exercise shows it.
public struct LineSet: Equatable, Sendable {
    public enum State: Equatable, Sendable {
        case logged
        case current
        case toCome

        /// The state as VoiceOver reads it after the set's name: "logged", "current", "to
        /// come". While a rest runs before it no set is under way, so the set whose turn comes
        /// is "next", as the row reads the set before it "done".
        public func spoken(resting: Bool) -> String {
            switch self {
            case .logged: String(localized: "logged")
            case .current where resting: String(localized: "next")
            case .current: String(localized: "current")
            case .toCome: String(localized: "to come")
            }
        }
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
        // Worked out once: each is a walk of the whole workout.
        let currentSet = currentSet
        let logged = Set(workoutSession.sets.lazy.filter { $0.row == row }.map(\.planned))
        return item.rounds.map { round in
            let sets = item.sides.map { PlannedSet(row: row, round: round, side: $0) }
            let done = sets.filter { $0.isDone(in: logged) }
            let state: LineSet.State = if done.count == sets.count {
                .logged
            } else if let currentSet, sets.contains(currentSet) {
                .current
            } else {
                .toCome
            }
            let shown = done.first ?? (state == .current ? currentSet : nil) ?? sets[0]
            return LineSet(
                round: round,
                state: state,
                numbers: numbers(of: shown) ?? item.plannedNumbers(round: round),
                set: state == .toCome || sheetParts(of: shown).isEmpty ? nil : shown,
            )
        }
    }

    /// What `set`'s own sheet steps, in order: its reps, time, or distance, then its weight where
    /// its row holds one; empty where it opens no sheet. A timed set not yet logged steps its
    /// weight alone, since its count gives its time; one done a side at a time, now or before Per
    /// side was turned off, opens nothing yet, its two sides' numbers not settled.
    public func sheetParts(of set: PlannedSet) -> [PlanPart] {
        let done = workoutSession.loggedSets(doing: set)
        guard set.side == nil, done.allSatisfy({ $0.planned == set }),
              let row = workout.exercises.first(where: { $0.id == set.row })
        else { return [] }
        let isLogged = !done.isEmpty
        let target: [PlanPart] = row.plan.target.isTime && !isLogged ? [] : [.target]
        return target + (row.plan.weight == nil ? [] : [.weight])
    }
}
