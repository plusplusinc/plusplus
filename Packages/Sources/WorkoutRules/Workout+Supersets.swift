import Foundation

// Supersets: rows next to each other that share a `supersetID`, done one round at a time. A
// superset is at least two rows long and in one piece, and its rows share one round count, their
// `plan.sets`, since rounds alternate, and one rest after a round. Every rule here keeps that true
// by writing both through `formSuperset`.

/// What a drag from one row's node to another's makes of the workout's supersets: one superset of
/// the rows it spans.
public struct Regrouping: Equatable, Sendable {
    public var workout: Workout
    /// The rows the drag spans, from its anchor to the row reached, in order.
    public var span: [WorkoutExercise.ID]

    /// The rows of the superset the drag makes, the span's; none when it spans one row.
    public var superset: [WorkoutExercise.ID] {
        span.count > 1 ? span : []
    }
}

extension Workout {
    /// The rows joined to the row after them, in a superset with it.
    public var joinedToNext: Set<WorkoutExercise.ID> {
        Set(zip(exercises, exercises.dropFirst()).compactMap { row, next in
            row.supersetID != nil && row.supersetID == next.supersetID ? row.id : nil
        })
    }

    /// The rows with one set, and the members of a superset of one round, which is done back to
    /// back and doesn't repeat. A superset with a member of more sets, which only unequal stored
    /// counts would make, still goes round for it (`setOrder`), so none of its rows are here.
    public var doneOnce: Set<WorkoutExercise.ID> {
        let repeating = Set(exercises.lazy.filter { $0.plan.sets > 1 }.compactMap(\.supersetID))
        return Set(
            exercises.lazy
                .filter { $0.plan.sets <= 1 && $0.supersetID.map(repeating.contains) != true }
                .map(\.id),
        )
    }

    public func isInSuperset(_ id: WorkoutExercise.ID) -> Bool {
        exercises.first { $0.id == id }?.supersetID != nil
    }

    /// Whether `id` is in a superset of more than one round, so its place reads as a round; in one
    /// done once it reads as a lone exercise's, "Set 1 of 1", which doesn't suggest repeating.
    public func goesInRounds(_ id: WorkoutExercise.ID) -> Bool {
        guard let superset = exercises.first(where: { $0.id == id })?.supersetID
        else { return false }
        return exercises.contains { $0.supersetID == superset && $0.plan.sets > 1 }
    }

    /// The other rows in `id`'s superset, in order; none for a plain row.
    public func partners(of id: WorkoutExercise.ID) -> [WorkoutExercise] {
        guard let superset = exercises.first(where: { $0.id == id })?.supersetID else { return [] }
        return exercises.filter { $0.supersetID == superset && $0.id != id }
    }

    /// The names of the other rows in `id`'s superset as a list ("Bench press and Plank"), or nil
    /// for a plain row.
    public func partnerNames(of id: WorkoutExercise.ID) -> String? {
        let names = partners(of: id).map(\.exercise.name)
        return names.isEmpty ? nil : names.formatted(.list(type: .and))
    }

    /// What VoiceOver says of a superset's member, its partners by name, so two supersets next to
    /// each other read apart: "In a superset with Plank", or for one in `doneOnce`, whose loop has
    /// no arrows, "Back to back with Plank"; nil for a plain row. A workout under way has its own
    /// (`LiveWorkout.doneOnce`).
    public func supersetText(
        of id: WorkoutExercise.ID,
        doneOnce: Set<WorkoutExercise.ID>,
    ) -> String? {
        partnerNames(of: id).map { names in
            doneOnce.contains(id)
                ? "Back to back with \(names)" : "In a superset with \(names)"
        }
    }

    /// The same, of the workout as planned.
    public func supersetText(of id: WorkoutExercise.ID) -> String? {
        supersetText(of: id, doneOnce: doneOnce)
    }

    /// What holding `held`'s node and dragging it to `reach`'s would make. A superset's first or
    /// last row is one of its ends: held, it moves that end, and the superset becomes the rows from
    /// its other end to `reach`, its rows left out going plain. Any other row draws a new superset,
    /// from itself to `reach`. Either way the rows spanned take the held row's round count, which
    /// for an end is its superset's, and its rest, taken from a spanned row that set it where its
    /// own is automatic.
    ///
    /// Rows in the span leave whatever superset they were in. What remains of a superset the span
    /// cut through stays one where two or more rows remain next to each other, and a lone row goes
    /// plain, as does a span of one row. Nil when either row is missing, they are the same row, or
    /// they are in different sections, which no superset spans: a drop there changes nothing.
    public func regrouped(
        holding held: WorkoutExercise.ID,
        reaching reach: WorkoutExercise.ID,
    ) -> Regrouping? {
        guard let from = exercises.firstIndex(where: { $0.id == held }),
              let to = exercises.firstIndex(where: { $0.id == reach }), from != to,
              exercises[from].sectionID == exercises[to].sectionID
        else { return nil }
        var rows = exercises
        let (anchor, moved) = anchor(holding: from)
        // An end's superset is redrawn from its other end: its rows left out go plain.
        for row in moved.map(Array.init) ?? [] {
            rows[row].supersetID = nil
        }
        let span = min(anchor, to) ... max(anchor, to)
        // A span of one row is the held end's own, already gone plain above.
        if span.count > 1 {
            // Its own id, so it never runs on into a superset its ends were cut from.
            rows.formSuperset(UUID(), at: span, like: from)
        }
        var workout = self
        workout.exercises = rows
        workout.normalizeSections()
        let members = span.map { exercises[$0].id }
        return Regrouping(workout: workout, span: members)
    }

    /// What holding `held`'s node picks up, before the finger moves: its whole superset when it is
    /// one of the superset's ends, whose end the drag will move, and the row alone otherwise.
    public func pickedUp(holding held: WorkoutExercise.ID) -> [WorkoutExercise.ID] {
        guard let from = exercises.firstIndex(where: { $0.id == held }) else { return [] }
        let range = anchor(holding: from).moved ?? from ... from
        return range.map { exercises[$0].id }
    }

    /// Where a drag from the row at `from` is anchored: the other end of its superset when it is
    /// one of its ends, with that superset's rows, whose end it moves; the row itself otherwise.
    private func anchor(holding from: Int) -> (index: Int, moved: ClosedRange<Int>?) {
        guard let run = supersetRun(at: from), from == run.lowerBound || from == run.upperBound
        else { return (from, nil) }
        return (from == run.lowerBound ? run.upperBound : run.lowerBound, run)
    }

    /// Applies `regrouped(holding:reaching:)`. Returns false when it changes nothing.
    @discardableResult
    public mutating func regroup(
        holding held: WorkoutExercise.ID,
        reaching reach: WorkoutExercise.ID,
    ) -> Bool {
        guard let regrouping = regrouped(holding: held, reaching: reach) else { return false }
        self = regrouping.workout
        return true
    }

    /// Removes the row `id`; a superset left with one row leaves it plain, and a section left with
    /// none stays.
    public mutating func remove(_ id: WorkoutExercise.ID) {
        exercises.removeAll { $0.id == id }
        normalizeSections()
    }

    /// Writes `row`'s plan back over the row with its id, its superset and that superset's rest
    /// staying the workout's. A changed round count in a superset changes every member's, since
    /// they share it.
    public mutating func update(_ row: WorkoutExercise) {
        guard let index = exercises.firstIndex(where: { $0.id == row.id }) else { return }
        let old = exercises[index]
        exercises[index].plan = row.plan
        guard let superset = old.supersetID, row.plan.sets != old.plan.sets,
              let run = supersetRun(at: index)
        else { return }
        exercises.formSuperset(superset, at: run, rounds: row.plan.sets, rest: old.roundRest)
    }

    /// Whether `id` and its neighbor on `side` could be joined: there is one, and they aren't in
    /// one superset yet.
    public func canJoin(_ id: WorkoutExercise.ID, _ side: WorkoutNeighbor) -> Bool {
        neighborIndices(of: id, side).map { !isJoined($0.index, $0.other) } ?? false
    }

    /// The row next to `id` on `side` in its section, if there is one.
    public func neighbor(of id: WorkoutExercise.ID, _ side: WorkoutNeighbor) -> WorkoutExercise? {
        neighborIndices(of: id, side).map { exercises[$0.other] }
    }

    /// Joins `id` with its neighbor on `side`: the supersets either is in, or the plain row, become
    /// one superset, with `id`'s round count and its rest, each it never set taken from a row
    /// that set it. Unlike a drag, which draws a superset of just the
    /// rows it spans, a join takes nothing out of a superset.
    public mutating func join(_ id: WorkoutExercise.ID, _ side: WorkoutNeighbor) {
        guard canJoin(id, side), let pair = neighborIndices(of: id, side) else { return }
        let (mine, theirs) = (supersetRun(at: pair.index), supersetRun(at: pair.other))
        let first = min(mine?.lowerBound ?? pair.index, theirs?.lowerBound ?? pair.other)
        let last = max(mine?.upperBound ?? pair.index, theirs?.upperBound ?? pair.other)
        let superset = exercises[pair.index].supersetID ?? exercises[pair.other].supersetID
            ?? UUID()
        exercises.formSuperset(superset, at: first ... last, like: pair.index)
    }

    /// Takes `id` out of its superset as a plain row: in place at either end of it, and from the
    /// middle, to just below it, the rest staying joined.
    public mutating func leaveSuperset(_ id: WorkoutExercise.ID) {
        guard let index = exercises.firstIndex(where: { $0.id == id }),
              let run = supersetRun(at: index)
        else { return }
        if index == run.lowerBound || index == run.upperBound {
            exercises[index].supersetID = nil
            normalizeSections()
        } else {
            move(id, to: slot(after: run.upperBound, in: exercises[index].sectionID))
        }
    }

    /// The indices of the superset the row at `index` is in, or nil for a plain row.
    func supersetRun(at index: Int) -> ClosedRange<Int>? {
        guard exercises[index].supersetID != nil else { return nil }
        var first = index
        var last = index
        while first > 0, isJoined(first - 1, first) {
            first -= 1
        }
        while last < exercises.count - 1, isJoined(last, last + 1) {
            last += 1
        }
        return first ... last
    }

    /// Whether the rows at two indices, next to each other, are in one superset. False when
    /// either is out of range.
    private func isJoined(_ first: Int, _ second: Int) -> Bool {
        guard exercises.indices.contains(first), exercises.indices.contains(second),
              let superset = exercises[first].supersetID
        else { return false }
        return exercises[second].supersetID == superset
    }

    private func neighborIndices(
        of id: WorkoutExercise.ID,
        _ side: WorkoutNeighbor,
    ) -> (index: Int, other: Int)? {
        guard let index = exercises.firstIndex(where: { $0.id == id }) else { return nil }
        let other = side == .above ? index - 1 : index + 1
        guard exercises.indices.contains(other),
              exercises[other].sectionID == exercises[index].sectionID
        else { return nil }
        return (index, other)
    }
}

extension [WorkoutExercise] {
    /// Where every rule writes a superset's round count and rest: the rows at `indices` become
    /// the superset `id`, every one with `rounds` and `rest`, so its members never disagree. A
    /// rule that changes either calls this rather than a loop of its own.
    mutating func formSuperset(
        _ id: UUID,
        at indices: some Collection<Int>,
        rounds: Int,
        rest: Rest,
    ) {
        for row in indices {
            self[row].supersetID = id
            self[row].plan.sets = rounds
            self[row].roundRest = rest
        }
    }

    /// Makes the rows at `indices` one superset with the round count of the row at `source`, and
    /// its rest, each part it never set taken from the first of the rows that set it
    /// (`Rest.filled(from:)`).
    mutating func formSuperset(_ id: UUID, at indices: some Collection<Int>, like source: Int) {
        let rest = self[source].roundRest.filled(from: indices.map { self[$0].roundRest })
        formSuperset(id, at: indices, rounds: self[source].plan.sets, rest: rest)
    }

    /// Restores what every superset holds to: in one piece, so a second run of an id gets an id
    /// of its own; at least two rows, so a run of one goes plain; and one round count, its first
    /// row's, and one rest, its first row's or, where that is automatic, the first member's set
    /// by hand. A plain row has no superset's rest.
    package mutating func normalizeSupersets() {
        var seen = Set<UUID>()
        var start = startIndex
        while start < endIndex {
            guard let superset = self[start].supersetID else {
                start += 1
                continue
            }
            var end = start + 1
            while end < endIndex, self[end].supersetID == superset {
                end += 1
            }
            if end - start == 1 {
                self[start].supersetID = nil
            } else {
                let kept = seen.contains(superset) ? UUID() : superset
                seen.insert(kept)
                formSuperset(kept, at: start ..< end, like: start)
            }
            start = end
        }
        // A plain row keeps no superset's rest, so a later join never brings back a stale one.
        for row in indices where self[row].supersetID == nil {
            self[row].roundRest = .neverSet
        }
    }
}
