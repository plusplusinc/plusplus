import Foundation

/// A run of a row's rounds done, or to do, as one exercise, with its superset's other rows
/// through the same rounds: a row of the workout as it was done today (`WorkoutParts`).
struct WorkoutPart: Equatable, Sendable {
    /// The workout's own row.
    let row: WorkoutExercise.ID
    /// The row's round that is this part's first.
    let first: Int
    let count: Int
    let exerciseID: Exercise.ID
    /// Whether that is the exercise its row is now.
    let isPresent: Bool
    /// The superset its rows make; nil for one alone.
    let supersetID: UUID?
    /// Whether the superset, or the lone row, it is of reads as more than it is.
    let isCut: Bool
    /// Whether it is the one the plan's edits go to: the last of its row's present exercise.
    fileprivate(set) var isOpen = false

    /// The row's own id where the plan's edits go to it, so the row on screen stays the same row
    /// through a swap; else one made from the row and the round it starts at, the same through
    /// later logs and swaps, a relaunch, and on the Watch.
    var id: WorkoutExercise.ID {
        isOpen ? row : row.part(from: first)
    }

    var rounds: Range<Int> {
        first ..< first + count
    }
}

extension [WorkoutPart] {
    /// Where `set`, one of the workout's own, is shown: in the part with its round, and one past
    /// the row's sets, as after they were lowered, in its last. Itself for a row gone.
    func shown(_ set: PlannedSet) -> PlannedSet {
        let parts = filter { $0.row == set.row }
        guard let part = parts.first(where: { set.round < $0.rounds.upperBound }) ?? parts.last
        else { return set }
        return PlannedSet(row: part.id, round: set.round - part.first + 1, side: set.side)
    }
}

extension WorkoutPart {
    /// The workout's parts: nil where every round was done as, or is left to, its row's exercise.
    ///
    /// Each superset, or lone row, is cut after every round where one of its exercises is another
    /// in the round after: as logged, its first side speaking for both, or for one not logged,
    /// the one its row is now. So every part of a superset holds its partners' sets for its own
    /// rounds, and the parts in order are the order the sets come up in.
    static func parts(of live: LiveWorkout) -> [Self]? {
        let now = Dictionary(
            live.workout.exercises.map { ($0.id, $0.exercise.id) },
            uniquingKeysWith: { one, _ in one },
        )
        let logged = live.workoutSession.sets
        guard logged.contains(where: { set in now[set.row].map { $0 != set.exerciseID } ?? false })
        else { return nil }
        var done: [PlannedSet: Exercise.ID] = [:]
        for set in logged where set.side != .right || done[set.planned.wholeSet] == nil {
            done[set.planned.wholeSet] = set.exerciseID
        }
        var parts: [Self] = []
        var start = live.workout.exercises.startIndex
        while start < live.workout.exercises.endIndex {
            let run = live.workout.supersetRun(at: start) ?? start ... start
            parts += cutting(Array(live.workout.exercises[run])) { row, round in
                done[PlannedSet(row: row.id, round: round, side: nil)] ?? row.exercise.id
            }
            start = run.upperBound + 1
        }
        guard parts.contains(where: \.isCut) else { return nil }
        for row in now.keys {
            if let index = parts.lastIndex(where: { $0.row == row && $0.isPresent }) {
                parts[index].isOpen = true
            }
        }
        return parts
    }

    /// The parts of `members`, a superset's rows or a lone one, each done as `exercise` says.
    private static func cutting(
        _ members: [WorkoutExercise],
        as exercise: (WorkoutExercise, Int) -> Exercise.ID,
    ) -> [Self] {
        let last = members.map(\.rounds.upperBound).max() ?? 1
        let ends = (1 ..< last).filter { round in
            members.contains {
                $0.rounds.contains(round + 1) && exercise($0, round) != exercise($0, round + 1)
            }
        } + [last]
        let isCut = ends.count > 1 || members.contains { exercise($0, 1) != $0.exercise.id }
        var first = 1
        return ends.flatMap { end in
            defer { first = end + 1 }
            let there = members.filter { $0.rounds.contains(first) }
            return there.map { member in
                let exerciseID = exercise(member, first)
                let superset = there.count > 1 ? member.supersetID : nil
                return Self(
                    row: member.id,
                    first: first,
                    count: min(end, member.rounds.upperBound) - first + 1,
                    exerciseID: exerciseID,
                    isPresent: exerciseID == member.exercise.id,
                    supersetID: end == last ? superset : superset?.part(from: first),
                    isCut: isCut,
                )
            }
        }
    }

    /// The part as a row, `row` being the workout's own in `live`: the row's plan for its rounds,
    /// or, done as another exercise, that one as logged, and what a set doesn't say as `exercises`
    /// has it. Its rests read what the workout's own are.
    func item(
        of row: WorkoutExercise,
        in live: LiveWorkout,
        knowing exercises: ExerciseList,
    ) -> WorkoutExercise {
        guard isCut else { return row }
        var plan = row.plan
        var exercise = row.exercise
        if isPresent {
            plan.cut(from: first)
            plan.sets = count
        } else {
            let sets = live.workoutSession.sets.filter {
                $0.row == row.id && rounds.contains($0.round)
            }
            plan = self.plan(asLogged: sets, or: row.plan)
            exercise = Exercise(
                id: exerciseID,
                asLogged: sets.filter { $0.exerciseID == exerciseID },
                plan: plan,
                inPlaceOf: row.exercise,
                known: exercises.exercise(id: exerciseID),
            )
        }
        let round = live.workout.restAfterRound(of: row.id)
        plan.rest = .byHand(seconds: supersetID == nil ? round ?? row.rest : row.rest)
        return WorkoutExercise(
            id: id,
            exercise: exercise,
            plan: plan,
            supersetID: supersetID,
            roundRest: supersetID == nil ? .neverSet : .byHand(seconds: round ?? 0),
        )
    }

    /// The plan `sets`, the part's as logged, were done to, each round's its own where they differ.
    private func plan(asLogged sets: [LoggedSet], or plan: ExercisePlan) -> ExercisePlan {
        let planned = rounds.compactMap { round in
            (sets.first { $0.round == round && $0.side != .right }
                ?? sets.first { $0.round == round })?.plannedNumbers
        }
        guard let one = planned.first else { return plan }
        var logged = ExercisePlan(sets: count, target: one.target, weight: one.weight)
        switch one.target {
        case let .reps(constant):
            logged.repsBySet = .init(each: planned.map { $0.target.reps ?? constant })
        case let .time(constant):
            logged.secondsBySet = .init(each: planned.map { $0.target.seconds ?? constant })
        case let .distance(constant):
            logged.distanceBySet = .init(each: planned.map { numbers in
                guard case let .distance(distance) = numbers.target.shown(in: constant.unit)
                else { return constant.amount }
                return distance.amount
            })
        }
        if let weight = one.weight {
            logged.weightBySet = .init(each: planned.map {
                ($0.weight ?? weight).shown(in: weight.unit).amount
            })
        }
        return logged
    }
}

extension SetValues {
    /// Each set's own where they differ; else Constant, with none kept.
    fileprivate init(each values: [Value]) {
        self = values.allSatisfy { $0 == values.first }
            ? Self() : Self(isVariable: true, values: values)
    }

    /// Those of the sets from round `first` on, now the first.
    fileprivate mutating func cut(from first: Int) {
        values = values.count >= first
            ? Array(values.dropFirst(first - 1)) : values.last.map { [$0] } ?? []
    }

    /// Those of the sets in `rounds`, in that order, then those kept past the row's `sets`.
    fileprivate mutating func pick(_ rounds: [Int], of sets: Int) {
        guard let last = values.last else { return }
        values = rounds.map { values.indices.contains($0 - 1) ? values[$0 - 1] : last }
            + values.dropFirst(sets)
    }

    /// These with `edited`, picked from them, back in its `rounds`, and every other of the row's
    /// `sets` at the number it read as, `constant` while these were Constant.
    fileprivate func taking(
        _ edited: Self,
        at rounds: [Int],
        of sets: Int,
        constant: Value,
    ) -> Self {
        guard !edited.values.isEmpty else {
            return Self(isVariable: edited.isVariable, values: values)
        }
        // As turning it Variable takes them (`setVariable(_:from:sets:)`).
        let isFresh = !isVariable && values.allSatisfy { $0 == values.first }
        var all = isFresh ? [] : values
        while all.count < sets {
            all.append(all.last ?? constant)
        }
        for (index, round) in rounds.enumerated() {
            all[round - 1] = edited.values.indices.contains(index)
                ? edited.values[index] : edited.values[edited.values.count - 1]
        }
        return Self(
            isVariable: edited.isVariable,
            values: Array(all.prefix(sets)) + edited.values.dropFirst(rounds.count),
        )
    }
}

extension ExercisePlan {
    /// The plan of the sets from round `first` on.
    fileprivate mutating func cut(from first: Int) {
        repsBySet.cut(from: first)
        secondsBySet.cut(from: first)
        distanceBySet.cut(from: first)
        weightBySet.cut(from: first)
    }

    /// The plan of the sets in `rounds` alone.
    func picking(_ rounds: [Int]) -> Self {
        var picked = self
        picked.sets = rounds.count
        picked.repsBySet.pick(rounds, of: sets)
        picked.secondsBySet.pick(rounds, of: sets)
        picked.distanceBySet.pick(rounds, of: sets)
        picked.weightBySet.pick(rounds, of: sets)
        return picked
    }

    /// This plan with `edited`, made of `base`, its sets in `rounds` (`picking(_:)`).
    func taking(_ edited: Self, since base: Self, at rounds: [Int]) -> Self {
        var taken = edited
        taken.sets = (sets + edited.sets - base.sets).clamped(to: PlanLimits.sets)
        // In the edit's units, as the plan then is.
        let weighed = weighed(in: edited.weight?.unit)
        var measured = self
        if case let .distance(distance) = edited.target {
            measured = self.measured(in: distance.unit)
        }
        taken.repsBySet = edited.repsBySet == base.repsBySet ? repsBySet
            : repsBySet.taking(edited.repsBySet, at: rounds, of: sets, constant: target.reps ?? 0)
        taken.secondsBySet = edited.secondsBySet == base.secondsBySet ? secondsBySet
            : secondsBySet.taking(
                edited.secondsBySet,
                at: rounds,
                of: sets,
                constant: target.seconds ?? 0,
            )
        taken.distanceBySet = edited.distanceBySet == base.distanceBySet ? measured.distanceBySet
            : measured.distanceBySet.taking(
                edited.distanceBySet,
                at: rounds,
                of: sets,
                constant: measured.target.distance?.amount ?? 0,
            )
        taken.weightBySet = edited.weightBySet == base.weightBySet ? weighed.weightBySet
            : weighed.weightBySet.taking(
                edited.weightBySet,
                at: rounds,
                of: sets,
                constant: weighed.weight?.amount ?? 0,
            )
        return taken
    }
}

extension SetTarget {
    fileprivate var reps: Int? {
        if case let .reps(reps) = self { reps } else { nil }
    }

    fileprivate var seconds: Int? {
        if case let .time(seconds) = self { seconds } else { nil }
    }

    fileprivate var distance: Distance? {
        if case let .distance(distance) = self { distance } else { nil }
    }
}

extension Exercise {
    /// The exercise `id` as `sets` were logged, the one a row was before `present`: its name as it
    /// was then, and how it was done read from the sets. What they don't say, whether a weight was
    /// in each hand, is `known`'s, the exercise as it is now: nil, as with it deleted, reads as one
    /// weight.
    fileprivate init(
        id: ID,
        asLogged sets: [LoggedSet],
        plan: ExercisePlan,
        inPlaceOf present: Exercise,
        known: Exercise?,
    ) {
        self.init(
            id: id,
            name: sets.lazy.compactMap(\.exerciseName).first ?? known?.name ?? "Exercise",
            muscleGroups: known?.muscleGroups ?? present.muscleGroups,
            equipment: known?.equipment ?? [],
            plan: plan,
            load: plan.weight == nil ? nil : known?.load ?? .single,
            perSide: sets.contains { $0.side != nil },
            tags: known?.tags ?? ExerciseTags(nil, []),
        )
    }
}

extension UUID {
    /// An id for the part of this row, or superset, from round `first` on: always the same one,
    /// and no other part's.
    fileprivate func part(from first: Int) -> Self {
        var bytes = uuid
        bytes.0 ^= 0xA5
        bytes.14 ^= UInt8(truncatingIfNeeded: first >> 8)
        bytes.15 ^= UInt8(truncatingIfNeeded: first)
        return Self(uuid: bytes)
    }
}
