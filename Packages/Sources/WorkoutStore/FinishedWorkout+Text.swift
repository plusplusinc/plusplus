import Foundation

// How the screen after a workout reads.

extension FinishedWorkout {
    /// What `row` asks for next time where that isn't its plan's, naming only what changed: "6
    /// reps · 70 lb"; nil where nothing did.
    public func nextText(
        of row: WorkoutExercise.ID,
        locale: Locale = .current,
    ) -> NextText? {
        guard let (before, after) = rows(row) else { return nil }
        return after.changes(
            since: before,
            countingSetsAs: setWord(before),
            locale: locale,
        )
    }

    /// `row`'s numbers for next time, as the current exercise's figures read
    /// (`WorkoutExercise.shownFigures(side:locale:namesMinutes:)`), a number that varies by set as
    /// its range, "6–10", and each that isn't the plan's with what it was.
    public func nextFigures(
        of row: WorkoutExercise.ID,
        locale: Locale = .current,
    ) -> [NextFigure] {
        guard let (before, after) = rows(row) else { return [] }
        let rounds = after.rounds.map {
            (now: after.plannedNumbers(round: $0), then: before.plannedNumbers(round: $0))
        }
        let changed = [
            rounds.contains { !$0.now.target.isSame(as: $0.then.target) },
            rounds.contains { !$0.now.hasSameWeight(as: $0.then) },
        ]
        let (then, now) = (before.rangeFigures(locale: locale), after.rangeFigures(locale: locale))
        // Too many to list, a range already says what they are.
        let isListed = after.plannedSets.isListed
        let inOrder = after.numberParts(locale: locale)
        return zip([PlanPart.target, .weight], now).enumerated().map { index, figure in
            let (part, shown) = figure
            let was = changed[index] && then.indices.contains(index) ? then[index] : nil
            // Its own unit where that changed with it, as 45 seconds to 1:00 min.
            let wasText = was.map { $0.unit == shown.unit ? $0.number : "\($0.number) \($0.unit)" }
            let spoken = after.spokenValue(of: part, locale: locale)
            // In order only while its caption has nothing else to say, or where the order is all
            // that changed, its range the same.
            let lists = isListed && after.isVariable(part)
                && (was == nil || was?.number == shown.number)
            return NextFigure(
                part: part,
                number: shown.number,
                unit: lists ? inOrder[index].text : shown.unit,
                was: wasText.map { String(localized: "was \($0)") },
                spoken: was == nil ? spoken
                    : spoken + ", was " + before.spokenValue(of: part, locale: locale),
            )
        }
    }

    /// How many sets next time asks for, where another number of them was done or is asked for:
    /// "3 sets", or once that isn't the plan's, "2 sets, was 3"; else nil.
    public func nextSets(of row: WorkoutExercise.ID, locale: Locale = .current) -> String? {
        guard let (before, after) = rows(row), let word = setWord(before),
              partsToSet(of: row).contains(.sets) || before.plan.sets != after.plan.sets
        else { return nil }
        let sets = counted(after.plan.sets, word, word + "s", locale: locale)
        return before.plan.sets == after.plan.sets ? sets
            : sets + ", was \(before.plan.sets.localized(locale))"
    }

    /// What a set of `row` is called; nil where another row of its superset speaks for its rounds.
    private func setWord(_ row: WorkoutExercise) -> String? {
        guard workout.speaksForRounds(row) else { return nil }
        return workout.goesInRounds(row.id) ? "round" : "set"
    }

    /// `row` as at the finish, and as it will be next time.
    private func rows(
        _ row: WorkoutExercise.ID,
    ) -> (before: WorkoutExercise, after: WorkoutExercise)? {
        guard let before = workout.exercises.first(where: { $0.id == row }),
              let after = next.exercises.first(where: { $0.id == row })
        else { return nil }
        return (before, after)
    }
}

/// One of a row's numbers for next time, large, with what it counts under it.
public struct NextFigure: Equatable, Sendable {
    public let part: PlanPart
    /// "55", or "6–10" where the sets vary.
    public let number: String
    /// "lb", "reps per side", or where the sets vary as planned, each in order, "10, 8, 6 reps".
    public let unit: String
    /// "was 45", where it isn't the plan's.
    public let was: String?
    /// "55 pounds, was 45 pounds", for VoiceOver.
    public let spoken: String
}

/// Next time's changed numbers in a line, and as VoiceOver says them: "70 lb", "70 pounds".
public struct NextText: Equatable, Sendable {
    public let text: String
    public let spoken: String
}

extension WorkoutExercise {
    /// Its figures as the current exercise shows them, one whose sets vary as its lowest and
    /// highest, a time then on one clock, "0:45–1:30".
    fileprivate func rangeFigures(locale: Locale) -> [PlanFigure] {
        let figures = shownFigures(side: nil, locale: locale)
        return figures.enumerated().map { index, figure in
            let part = index == 0 ? PlanPart.target : .weight
            let amounts = plannedSets.amounts(of: part)
            guard isVariable(part), let low = amounts.min(), let high = amounts.max(),
                  let lowest = amounts.firstIndex(of: low),
                  let highest = amounts.firstIndex(of: high)
            else { return figure }
            let ends = (low == high ? [highest] : [lowest, highest]).map { at(round: $0 + 1) }
                .map { (figures: $0.shownFigures(side: nil, locale: locale), row: $0) }
            let unit = ends[ends.count - 1].figures[index].unit
            let numbers = ends.map { end in
                end.figures[index].unit == unit ? end.figures[index].number
                    : end.row.plan.target.figureText(locale: locale)
            }
            return PlanFigure(number: numbers.joined(separator: "–"), unit: unit)
        }
    }

    /// The numbers of its plan that aren't those of `before`, the same row earlier; its sets,
    /// called a `countingSetsAs`, left out for nil.
    fileprivate func changes(
        since before: WorkoutExercise,
        countingSetsAs word: String?,
        locale: Locale,
    ) -> NextText? {
        let rounds = rounds.map {
            (now: plannedNumbers(round: $0), then: before.plannedNumbers(round: $0))
        }
        var parts: [NextText] = []
        if let word, plan.sets != before.plan.sets {
            let sets = counted(plan.sets, word, word + "s", locale: locale)
            parts.append(.init(text: sets.replacing(" ", with: noBreakSpace), spoken: sets))
        }
        let line = numberParts(locale: locale)
        if rounds.contains(where: { !$0.now.target.isSame(as: $0.then.target) }) {
            parts += line.prefix(1)
        }
        if rounds.contains(where: { !$0.now.hasSameWeight(as: $0.then) }) {
            parts += line.dropFirst()
        }
        guard !parts.isEmpty else { return nil }
        return NextText(
            text: parts.map(\.text).joined(separator: " · "),
            spoken: parts.map(\.spoken).joined(separator: ", "),
        )
    }
}

/// A row's steps for next time, which move every set.
extension WorkoutExercise {
    /// Moves a part a step in every set, each from its own number where they vary.
    public mutating func stepEverySet(_ part: PlanPart, by direction: StepDirection) {
        guard canStepEverySet(part, by: direction) else { return }
        guard isVariable(part) else { return step(part, by: direction) }
        for round in rounds {
            step(part, round: round, by: direction)
        }
    }

    /// Whether every set can move that way: with one at its limit they would even out.
    public func canStepEverySet(_ part: PlanPart, by direction: StepDirection) -> Bool {
        guard isVariable(part) else { return canStep(part, by: direction) }
        return rounds.allSatisfy { at(round: $0).canStep(part, by: direction) }
    }
}
