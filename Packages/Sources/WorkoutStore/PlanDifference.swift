import Foundation

/// How a number as done stands against the one planned for it.
public enum AgainstPlan: Equatable, Sendable {
    case same
    case more
    case less

    init(_ done: Double, planned: Double, within slack: Double = 0) {
        self = abs(done - planned) <= slack ? .same : done > planned ? .more : .less
    }
}

/// An exercise a finished workout did at other numbers than its plan's: what was planned, what
/// was done, and the plan that would ask for what was done next time. Only the numbers that
/// differ are in it.
public struct PlanDifference: Identifiable, Equatable, Sendable {
    /// One of the plan's values that differs: its sets, its target, or its weight.
    public struct Part: Equatable, Sendable {
        /// As planned: "135 lb", or each set's where they vary, "12, 10, 8 reps".
        public let planned: String
        /// As done, one number where every set's is the same, else each set's.
        public let done: [Number]
        /// After the last number, " reps", " mi", " lb/side"; empty for a time.
        public let unit: String
    }

    public struct Number: Equatable, Sendable {
        public let text: String
        public let against: AgainstPlan
    }

    /// Its row in the workout.
    public let id: WorkoutExercise.ID
    public let name: String
    public let parts: [Part]
    /// Its row's plan, asking for what was done.
    let plan: ExercisePlan
}

extension PlanDifference.Part {
    /// "145 lb", "10, 9, 8 reps".
    public var doneText: String {
        done.map(\.text).joined(separator: ", ") + unit
    }

    /// Which way all of it went where each number that differs went the same way; nil where some
    /// went up and some down.
    public var direction: AgainstPlan? {
        let ways = Set(done.map(\.against)).subtracting([.same])
        return ways.count == 1 ? ways.first : nil
    }
}

/// What one round of a row did, beside what it was planned at.
private struct DoneRound {
    let done: SetNumbers
    let planned: SetNumbers
}

extension WorkoutSession {
    /// Each row of `workout`, the workout as it stood at the finish, done at other numbers than
    /// its plan's, in the workout's order. A set is held against the numbers planned as it was
    /// logged, so a plan edited mid-workout is no difference by itself; a count's +15 s is one. A
    /// set done a side at a time counts as its lesser side (`LoggedRound.counted`). One with no
    /// set done is none of these (`notDone(in:)`).
    func differences(in workout: Workout, locale: Locale) -> [PlanDifference] {
        var supersets: Set<UUID> = []
        return workout.exercises.compactMap { row in
            // A superset's rounds are one number for all its rows, so the first speaks for them.
            let speaksForRounds = row.supersetID.map { supersets.insert($0).inserted } ?? true
            let members = row.supersetID.map { id in
                workout.exercises.filter { $0.supersetID == id }.map(\.id)
            } ?? [row.id]
            let rounds = members.map { doneRounds(of: $0).count }.max() ?? 0
            return difference(
                of: row,
                rounds: speaksForRounds ? rounds : nil,
                locale: locale,
            )
        }
    }

    /// The names of `workout`'s exercises with no set done, in its order.
    func notDone(in workout: Workout) -> [String] {
        let done = Set(sets.map(\.row))
        return workout.exercises.filter { !done.contains($0.id) }.map(\.exercise.name)
    }

    /// `row`'s rounds done, by round.
    private func doneRounds(of row: WorkoutExercise.ID) -> [Int: DoneRound] {
        Dictionary(grouping: sets.filter { $0.row == row }, by: \.round).mapValues { sides in
            let counted = LoggedRound(round: sides[0].round, sides: sides).counted
            return DoneRound(done: counted.numbers, planned: counted.plannedNumbers)
        }
    }

    /// `rounds`, how many were done where this row speaks for them; nil where another does.
    private func difference(
        of row: WorkoutExercise,
        rounds: Int?,
        locale: Locale,
    ) -> PlanDifference? {
        let done = doneRounds(of: row.id)
        guard !done.isEmpty else { return nil }
        var parts: [PlanDifference.Part] = []
        var plan = row.plan
        if let rounds, rounds > 0, rounds < row.plan.sets {
            plan.sets = rounds
            parts.append(.init(
                planned: Self.sets(row.plan.sets, locale: locale),
                done: [.init(text: rounds.localized(locale), against: .less)],
                unit: noBreakSpace + (rounds == 1 ? "set" : "sets"),
            ))
        }
        let numbers = RowNumbers(row: row, done: done, sets: plan.sets, locale: locale)
        if let target = numbers.target(into: &plan) {
            parts.append(target)
        }
        if let weight = numbers.weight(into: &plan) {
            parts.append(weight)
        }
        guard !parts.isEmpty else { return nil }
        return PlanDifference(id: row.id, name: row.exercise.name, parts: parts, plan: plan)
    }

    private static func sets(_ sets: Int, locale: Locale) -> String {
        counted(sets, "set", "sets", locale: locale).replacing(" ", with: noBreakSpace)
    }
}

extension SetTarget {
    /// What a plan can hold of its measure, a distance in its own unit.
    fileprivate var planLimits: ClosedRange<Double> {
        switch self {
        case .reps: PlanLimits.reps.asDoubles
        case .time: PlanLimits.seconds.asDoubles
        case let .distance(distance): distance.unit.readable
        }
    }
}

extension ExercisePlan {
    /// Plans each set at its own of `amounts`, in the target's measure and unit: Constant where
    /// all are the same, else Variable.
    fileprivate mutating func setTargets(_ amounts: [Double]) {
        let isVariable = Set(amounts).count > 1
        switch target {
        case .reps:
            repsBySet = SetValues(isVariable: isVariable, values: amounts.map { Int($0) })
            if !isVariable { target = .reps(Int(amounts[0])) }
        case .time:
            secondsBySet = SetValues(isVariable: isVariable, values: amounts.map { Int($0) })
            if !isVariable { target = .time(seconds: Int(amounts[0])) }
        case let .distance(distance):
            distanceBySet = SetValues(isVariable: isVariable, values: amounts)
            if !isVariable { target = .distance(Distance(amounts[0], distance.unit)) }
        }
    }
}

/// A row's reps, time, or distance and its weight, round by round, as planned and as done.
private struct RowNumbers {
    let row: WorkoutExercise
    let done: [Int: DoneRound]
    /// How many sets the plan would ask for next time.
    let sets: Int
    let locale: Locale

    /// The rounds done, in order.
    private var rounds: [DoneRound] {
        done.sorted { $0.key < $1.key }.map(\.value)
    }

    /// What `value` reads in each round of next time's plan: as done, or as planned for one not
    /// done.
    private func next<Value>(_ value: (SetNumbers) -> Value) -> [Value] {
        (1 ... max(sets, 1)).map { value(done[$0]?.done ?? row.plannedNumbers(round: $0)) }
    }

    private func planned<Value>(_ value: (SetNumbers) -> Value) -> [Value] {
        row.rounds.map { value(row.plannedNumbers(round: $0)) }
    }

    /// The reps, time, or distance done, where some differ, written into `plan`; nil where none
    /// do, where the plan already asks for them, or where the row has changed measure since. A
    /// distance is in the unit its exercise shows now, as a weight is below.
    func target(into plan: inout ExercisePlan) -> PlanDifference.Part? {
        let target = row.shownTarget
        let shown = { (numbers: SetNumbers) in
            numbers.target.shown(in: target.distanceUnit).shownAmount
        }
        let next = next { shown($0).clamped(to: target.planLimits) }
        let planned = planned(shown)
        guard rounds.allSatisfy({ $0.done.target.measure == target.measure }),
              rounds.contains(where: { !$0.done.target.isSame(as: $0.planned.target) }),
              next != Array(planned.prefix(sets))
        else { return nil }
        plan = plan.measured(in: target.distanceUnit)
        plan.setTargets(next)
        return .init(
            planned: Self.joined(planned.map(figure)) + unit(after: planned),
            done: Self.merged(rounds.map { round in
                .init(
                    text: figure(shown(round.done)),
                    against: AgainstPlan(
                        Double(round.done.target.amount),
                        planned: Double(round.planned.target.amount),
                    ),
                )
            }),
            unit: unit(after: rounds.map { shown($0.done) }),
        )
    }

    /// An amount of the row's measure, alone: "10", "0:45", "1.5".
    private func figure(_ amount: Double) -> String {
        switch row.shownTarget {
        case .reps: Int(amount).localized(locale)
        case .time: SetTarget.clock(Int(amount), locale: locale)
        case let .distance(distance):
            Distance(amount, distance.unit).number(locale: locale)
        }
    }

    /// What follows the last of `amounts`: " reps", " mi"; nothing after a time.
    private func unit(after amounts: [Double]) -> String {
        switch row.shownTarget {
        case .reps: noBreakSpace + (amounts.allSatisfy { $0 == 1 } ? "rep" : "reps")
        case .time: ""
        case let .distance(distance): noBreakSpace + distance.unit.rawValue
        }
    }

    /// The weight done, likewise, in the unit its exercise shows now; nil too for an exercise
    /// with none. A plan that takes it is stored in that unit, as an edit of its weight is.
    func weight(into plan: inout ExercisePlan) -> PlanDifference.Part? {
        guard let unit = row.shownWeight?.unit,
              rounds.allSatisfy({ $0.done.weight != nil }),
              rounds.contains(where: { !$0.done.hasSameWeight(as: $0.planned) })
        else { return nil }
        let shown = { (numbers: SetNumbers) in numbers.weight?.shown(in: unit).amount ?? 0 }
        let next = next { shown($0).clamped(to: PlanLimits.weight) }
        let planned = planned(shown)
        guard next != Array(planned.prefix(sets)) else { return nil }
        plan = plan.weighed(in: unit)
        plan.weightBySet = SetValues(isVariable: Set(next).count > 1, values: next)
        if !plan.weightBySet.isVariable {
            plan.weight = Weight(next[0], unit)
        }
        let text = { (amount: Double) in Weight(amount, unit).number(locale: locale) }
        let suffix = noBreakSpace + unit.rawValue + (row.exercise.load == .pair ? "/side" : "")
        return .init(
            planned: Self.joined(planned.map(text)) + suffix,
            done: Self.merged(rounds.map { round in
                .init(
                    text: text(shown(round.done)),
                    against: AgainstPlan(
                        round.done.weight?.kilograms ?? 0,
                        planned: round.planned.weight?.kilograms ?? 0,
                        within: Weight.sameMass,
                    ),
                )
            }),
            unit: suffix,
        )
    }

    /// One number where all are the same, else each: "10", "12, 10, 8".
    private static func joined(_ numbers: [String]) -> String {
        Set(numbers).count == 1 ? numbers[0] : numbers.joined(separator: ", ")
    }

    private static func merged(_ numbers: [PlanDifference.Number]) -> [PlanDifference.Number] {
        guard let first = numbers.first, numbers.allSatisfy({ $0 == first }) else {
            return numbers
        }
        return [first]
    }
}
