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
    /// Its numbers as done once logged, left then right for a set logged on two sides; else its
    /// own where changed; else its plan's. Never empty.
    public var sides: [OneSide]
    /// The side whose turn it is, on the current set of an exercise done one side at a time.
    public var currentSide: Side?
    /// What a tap on it opens: the set logged, its left side for one logged on two, or the one
    /// whose turn it is, or the side logged of one left half done; nil for a set with nothing
    /// logged to come, or one with nothing to step (`setsToStep(in:)`).
    public var set: PlannedSet?

    /// The numbers of one side, or of a set with none.
    public struct OneSide: Equatable, Sendable {
        public var side: Side?
        public var numbers: SetNumbers
    }
}

extension LineSet {
    /// A label as the line shows it, whole and where that doesn't fit.
    public struct Label: Equatable, Sendable {
        public var full: String
        public var short: String
        /// Whether it names the side the set is on, in place of its numbers.
        public var isSide = false
    }

    /// Its numbers, "10×35", or "10/8×35/30" where its sides differ, and its target alone,
    /// "10/8" (`SetNumbers.lineLabel`); but on the side whose turn it is, "Left", or "L". Before
    /// that side is up, `resting`, its numbers: no set is under way.
    public func label(resting: Bool, locale: Locale = .current) -> Label {
        if let currentSide, !resting {
            return Label(full: currentSide.text, short: currentSide.initial, isSide: true)
        }
        let short = bothSides(sides.map { $0.numbers.lineLabel(locale: locale).short })
        let weights = sides.compactMap { $0.numbers.weight?.number(locale: locale) }
        return Label(
            full: weights.isEmpty ? short : "\(short)×\(bothSides(weights))",
            short: short,
        )
    }

    /// Its state and numbers for VoiceOver: "logged, 8 reps, 35 pounds", "current, left, 10
    /// reps", "logged, left 10 reps, right 8 reps".
    public func spoken(resting: Bool, locale: Locale = .current) -> String {
        [
            state.spoken(resting: resting),
            resting ? nil : currentSide?.rawValue,
            spokenSides(sides.map { ($0.side, $0.numbers.spoken(locale: locale)) }),
        ]
        .compactMap(\.self).joined(separator: ", ")
    }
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
            let state: LineSet.State = if sets.allSatisfy({ $0.isDone(in: logged) }) {
                .logged
            } else if let currentSet, sets.contains(currentSet) {
                .current
            } else {
                .toCome
            }
            let current = state == .current ? currentSet : nil
            let steps = setsToStep(in: sets[0], current: current)
            let shown = state == .logged ? self.logged(in: sets[0]) : [current ?? sets[0]]
            return LineSet(
                round: round,
                state: state,
                sides: shown.map {
                    LineSet.OneSide(
                        side: $0.side,
                        numbers: numbers(of: $0) ?? item.plannedNumbers(round: round),
                    )
                },
                currentSide: current?.side,
                set: steps.first { $0 == current } ?? steps.first,
            )
        }
    }

    /// The sets of `set`'s round a sheet steps, each on its own: it, or, of one done a side at a
    /// time, the sides logged and the one whose turn it is, left then right, but none with
    /// nothing to step (`sheetParts(of:)`). As it was logged, whatever Per side is now.
    public func setsToStep(in set: PlannedSet) -> [PlannedSet] {
        setsToStep(in: set, current: currentSet)
    }

    private func setsToStep(in set: PlannedSet, current: PlannedSet?) -> [PlannedSet] {
        var sets = logged(in: set)
        if let current, current.wholeSet == set.wholeSet {
            // A set now done whole takes the place of a side logged before.
            sets = current.side == nil ? [current] : sets + [current]
        }
        return sets.filter { !sheetParts(of: $0).isEmpty }
    }

    /// What `set`'s round logged, left before right (`LoggedRound.ordered`).
    private func logged(in set: PlannedSet) -> [PlannedSet] {
        let sides = workoutSession.sets.filter { $0.planned.wholeSet == set.wholeSet }
        return LoggedRound(round: set.round, sides: sides).ordered.map(\.planned)
    }

    /// What `set`'s own sheet steps, in order: its reps, time, or distance, then its weight where
    /// its row holds one; empty where it opens no sheet. A timed set not yet logged steps its
    /// weight alone, since its count gives its time. A set logged another way than `set` names it,
    /// on its sides or whole, steps nothing itself: `setsToStep(in:)` gives those that do.
    public func sheetParts(of set: PlannedSet) -> [PlanPart] {
        let done = workoutSession.loggedSets(doing: set)
        guard done.allSatisfy({ $0.planned == set }),
              let row = workout.exercises.first(where: { $0.id == set.row })
        else { return [] }
        let isLogged = !done.isEmpty
        let target: [PlanPart] = row.plan.target.isTime && !isLogged ? [] : [.target]
        return target + (row.plan.weight == nil ? [] : [.weight])
    }

    /// `set`'s row at the set's own numbers, as its sheet steps them; a side's as that side's
    /// alone, "10 reps". Nil for a row gone.
    public func sheetRow(of set: PlannedSet) -> WorkoutExercise? {
        guard let row = row(of: set)?.at(set, in: self) else { return nil }
        guard set.side != nil else { return row }
        return WorkoutExercise(id: row.id, exercise: row.exercise.onOneSide, plan: row.plan)
    }
}
