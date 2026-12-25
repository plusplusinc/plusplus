import Foundation

/// A set done, beside its plan, as an exercise's sets list it.
public struct ReviewedSet: Identifiable, Equatable, Sendable {
    /// The set, whole: a set done a side at a time is one, not two.
    public let id: PlannedSet
    /// "Set 1", and with one side alone done, which, "Set 1 · Left".
    public let title: String
    /// "10 × 35 lb", or where its sides differ, both, "10/8 × 35/30 lb".
    public let done: String
    /// "10 × 40 lb", where it was done at other numbers than planned; else nil.
    public let planned: String?
    /// Whether any of its numbers went over its plan's, and whether any fell short.
    public let isMore: Bool
    public let isLess: Bool
    /// "Set 1, 10 reps at 35 pounds, planned 10 reps at 40 pounds".
    public let spoken: String
    /// What a tap on it opens to put right: the set, or each side it was logged on, left then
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
    public let row: WorkoutExercise

    /// What its sheet steps.
    public var parts: [PlanPart] {
        [.target] + (row.plan.weight == nil ? [] : [.weight])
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
            let planned = ways.isEmpty ? nil : TopSet(round.planned)
            let spokenPlan = planned.map {
                ", planned " + $0.spokenFigure(load: load, locale: locale)
            }
            return ReviewedSet(
                id: round.sides[0].planned.wholeSet,
                title: number + (lone.map { " · \($0.text)" } ?? ""),
                done: round.figure(load: load, locale: locale),
                planned: planned?.figure(load: load, locale: locale),
                isMore: ways.contains(.more),
                isLess: ways.contains(.less),
                spoken: number + (lone.map { ", \($0.rawValue)" } ?? "") + ", "
                    + round.spokenFigure(load: load, locale: locale)
                    + (spokenPlan ?? ""),
                editable: logged.compactMap { set in
                    row(of: set).map { EditableSet(id: set.planned, row: $0) }
                },
            )
        }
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
