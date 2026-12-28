import Foundation

/// A set done, beside its plan, as an exercise's sets list it.
public struct ReviewedSet: Identifiable, Equatable, Sendable {
    /// The set, whole: a set done a side at a time is one, not two.
    public let id: PlannedSet
    /// "Set 1", and with one side alone done, which, "Set 1 · Left".
    public let title: String
    /// Whether one side alone of it was done.
    public let isOneSide: Bool
    /// Its numbers as its bar's label reads them, "10×35", or where its sides differ, "10/8×35";
    /// of one number, with what it counts, "6 reps", "1.2 mi", as nothing by it says.
    public let label: LineSet.Label
    /// Whether any of its numbers went over its plan's, and whether any fell short.
    public let isMore: Bool
    public let isLess: Bool
    /// "Set 1, 10 reps at 35 pounds".
    public let spoken: String
    /// ", planned 10 reps at 40 pounds", or empty as planned.
    public let spokenPlan: String
    /// What of it can be put right: the set, or each side it was logged on, left then
    /// right. Empty where nothing can be: one whose exercise has been deleted, or one with a
    /// weight of an exercise that holds none now.
    public let editable: [EditableSet]
}

/// A set a finished workout logged, or a side of one, to put right on its own.
public struct EditableSet: Identifiable, Equatable, Sendable {
    /// The set as logged, on its side, which a correction names
    /// (`WorkoutSession.correcting(_:to:)`): a pair's whole set names neither side.
    public let id: PlannedSet
    /// A row of its exercise as it is now at the set's numbers.
    public var row: WorkoutExercise

    /// The numbers it has.
    public var parts: [PlanPart] {
        [.target] + (row.plan.weight == nil ? [] : [.weight])
    }
}

extension [EditableSet] {
    /// These with each value `edited` changed from `base`, as a plan's are
    /// (`ExercisePlan.merging(_:since:)`), and their own for the rest, a set only in some of the
    /// three included.
    public func merging(_ edited: Self, since base: Self) -> Self {
        map { set in
            guard let edited = edited.first(where: { $0.id == set.id }),
                  let base = base.first(where: { $0.id == set.id })
            else { return set }
            var set = set
            set.row.plan = set.row.plan.merging(edited.row.plan, since: base.row.plan)
            return set
        }
    }
}

extension LoggedExercise {
    /// Its sets in the order done, numbered from 1.
    public func sets(locale: Locale = .current) -> [ReviewedSet] {
        rounds.enumerated().map { index, round in
            let number = "Set \((index + 1).localized(locale))"
            let logged = round.ordered
            let lone = logged.count == 1 ? logged[0].side : nil
            let ways = round.ways
            let spokenPlan = ways.isEmpty ? "" : ", planned "
                + TopSet(round.planned).spokenFigure(load: load, locale: locale)
            return ReviewedSet(
                id: round.sides[0].planned.wholeSet,
                title: number + (lone.map { " · \($0.text)" } ?? ""),
                isOneSide: lone != nil,
                label: label(of: round, locale: locale),
                isMore: ways.contains(.more),
                isLess: ways.contains(.less),
                spoken: number + (lone.map { ", \($0.rawValue)" } ?? "") + ", "
                    + round.spokenFigure(load: load, locale: locale),
                spokenPlan: spokenPlan,
                editable: logged.compactMap { set in
                    row(of: set).map { EditableSet(id: set.planned, row: $0) }
                },
            )
        }
    }

    private func label(of round: LoggedRound, locale: Locale) -> LineSet.Label {
        let logged = round.ordered
        var label = LineSet(
            round: round.round,
            state: .logged,
            sides: logged.map { .init(side: $0.side, numbers: $0.numbers) },
        )
        .label(resting: true, locale: locale)
        let targets = logged.map { $0.numbers.target.text(locale: locale) }
        if logged.allSatisfy({ $0.numbers.weight == nil }), Set(targets).count == 1 {
            label.full = targets[0]
        }
        return label
    }

    private func row(of set: LoggedSet) -> WorkoutExercise? {
        guard let exercise, exercise.load != nil || set.numbers.weight == nil
        else { return nil }
        return WorkoutExercise(
            id: set.row,
            exercise: set.side == nil ? exercise : exercise.onOneSide,
            plan: ExercisePlan(
                sets: 1,
                target: set.numbers.target,
                weight: set.numbers.weight,
            ),
        )
    }
}

extension LoggedRound {
    /// The numbers it was planned at, in the units its own are in.
    var planned: SetNumbers {
        let numbers = counted.numbers
        return counted.plannedNumbers.shown(
            in: numbers.weight?.unit,
            numbers.target.distanceUnit,
        )
    }

    /// The ways its numbers went from the plan's, on either side; empty as planned.
    var ways: Set<AgainstPlan> {
        Set(kept.flatMap(\.againstPlan)).subtracting([.same])
    }
}
