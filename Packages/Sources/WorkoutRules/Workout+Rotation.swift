import Foundation

/// The side of the body a set of a per-side exercise works, each side its own set.
public enum Side: String, Sendable, CaseIterable {
    case left
    case right
}

/// One set of a workout as doing it will reach it: a row's set in a round, from 1, and for an
/// exercise done one side at a time, the side.
public struct PlannedSet: Hashable, Sendable {
    public let row: WorkoutExercise.ID
    public let round: Int
    /// Nil for an exercise not done per side.
    public let side: Side?

    /// `side` has no default, so a set built for a per-side exercise never leaves it out and
    /// matches no planned set: pass nil only for an exercise not done per side.
    public init(row: WorkoutExercise.ID, round: Int, side: Side?) {
        self.row = row
        self.round = round
        self.side = side
    }

    /// The same set on its last side, from any earlier side; nil for its last side, or a set
    /// not done per side. What follows a set's first side is read from here, with this side
    /// logged first, as its room is kept there.
    public var lastSide: Self? {
        guard let side, let last = Side.allCases.last, side != last else { return nil }
        return Self(row: row, round: round, side: last)
    }

    /// The set as a whole, with no side: the key a left and right pair counts as one set by.
    public var wholeSet: Self {
        Self(row: row, round: round, side: nil)
    }

    /// The ways it can have been logged, each the sets that together do it: itself; a side, as
    /// the set logged with no side before its exercise was per side; a set with no side, as both
    /// its sides, logged before Per side was turned off. So turning Per side on or off
    /// mid-workout keeps the sets done, and a set with one side done stays to do.
    var loggedWays: [[Self]] {
        let other = if side == nil {
            Side.allCases.map { Self(row: row, round: round, side: $0) }
        } else {
            [wholeSet]
        }
        return [[self], other]
    }

    /// Whether it is done, with `logged` logged (`loggedWays`): the one rule the phone, the Watch,
    /// and the Lock Screen read.
    public func isDone(in logged: Set<Self>) -> Bool {
        loggedWays.contains { $0.allSatisfy(logged.contains) }
    }
}

extension WorkoutSession {
    /// The sets it logged whole, each with no side (`PlannedSet.wholeSet`): a set logged with no
    /// side, or on both sides. One side alone is half a set, not counted.
    var wholeSetsDone: Set<PlannedSet> {
        let logged = Set(sets.map(\.planned))
        return Set(logged.lazy.map(\.wholeSet).filter { $0.isDone(in: logged) })
    }

    /// How many sets it did, a left and right pair one set: the count Log, the workout screen,
    /// and the Watch all give (`LiveWorkout.setsTally`).
    public var setsDone: Int {
        wholeSetsDone.count
    }

    /// The sets logged that did `set` (`PlannedSet.loggedWays`): the one, or both sides of a set
    /// now planned with none, left first. Empty for a set not done.
    public func loggedSets(doing set: PlannedSet) -> [LoggedSet] {
        for way in set.loggedWays {
            let found = way.compactMap { part in sets.first { $0.planned == part } }
            if found.count == way.count {
                return found
            }
        }
        return []
    }
}

/// How far a row is through its sets, as its set bars show it (`Workout.progress(of:logged:)`).
public struct RowProgress: Equatable, Sendable {
    public var done: Int
    public var total: Int
    /// For a row done one side at a time, the sides logged of its first set not yet done.
    public var sidesDone: Int?
    /// Which of its sets are done, from 0: the first `done`, but where an earlier one was taken
    /// back.
    public var doneSets: Set<Int>
    /// Which have their left side alone done: the set `sidesDone` is of, and, where an earlier one
    /// was taken back, a later one.
    public var halfSets: Set<Int>

    public init(
        done: Int = 0,
        total: Int = 0,
        sidesDone: Int? = nil,
        doneSets: Set<Int>? = nil,
        halfSets: Set<Int>? = nil,
    ) {
        self.done = done
        self.total = total
        self.sidesDone = sidesDone
        self.doneSets = doneSets ?? Set(0 ..< max(done, 0))
        self.halfSets = halfSets ?? (sidesDone == 1 ? [done] : [])
    }

    /// As it stands once the set in progress is done, on every side.
    public var afterSet: Self {
        let set = (0 ... doneSets.count).first { !doneSets.contains($0) } ?? done
        return Self(
            done: done + 1,
            total: total,
            sidesDone: sidesDone.map { _ in 0 },
            doneSets: doneSets.union([set]),
            halfSets: halfSets.subtracting([set]),
        )
    }
}

extension Workout {
    /// Every set of the workout in the order they are done: a plain row's sets one after
    /// another, and a superset's a round at a time, one set of each member in order (A1 B1 A2
    /// B2). A per-side exercise's set goes left then right, each side its own set, the two
    /// together in its turn of a round (A1L A1R B1). A member whose sets run out, which only
    /// unequal stored counts would make, drops out of the later rounds.
    public var setOrder: [PlannedSet] {
        var order: [PlannedSet] = []
        var start = exercises.startIndex
        while start < exercises.endIndex {
            let run = supersetRun(at: start) ?? start ... start
            order += Self.rounds(of: Array(exercises[run]))
            start = run.upperBound + 1
        }
        return order
    }

    /// The sets of `members`, a superset's rows or a plain one, a round at a time.
    private static func rounds(of members: [WorkoutExercise]) -> [PlannedSet] {
        let rounds = members.map(\.plan.sets).max() ?? 0
        return stride(from: 1, through: rounds, by: 1).flatMap { round in
            members.filter { $0.plan.sets >= round }.flatMap { member in
                member.sides.map { PlannedSet(row: member.id, round: round, side: $0) }
            }
        }
    }

    /// The rows done together with `id`, in order: its superset's, or itself alone; empty for a
    /// row the workout doesn't have.
    func group(of id: WorkoutExercise.ID) -> [WorkoutExercise] {
        guard let index = exercises.firstIndex(where: { $0.id == id }) else { return [] }
        return Array(exercises[supersetRun(at: index) ?? index ... index])
    }

    /// The sets `done` leaves to do (`PlannedSet.isDone(in:)`), in the order they come: the one
    /// rule for what is next on the phone, the Watch, and the Lock Screen. With no `jump`,
    /// `setOrder`'s. With one (`WorkoutSession.jump`), the set jumped to first, both its sides
    /// together; then the rest of its row's superset, a round at a time with each round starting
    /// from that row (B1 A1 B2 A2, having jumped to B); then `setOrder`'s. A jump whose row is
    /// gone changes nothing, so a set is up for as long as any is left.
    func setsLeft(notIn done: Set<PlannedSet>, jump: PlannedSet? = nil) -> [PlannedSet] {
        let left = setOrder.filter { !$0.isDone(in: done) }
        guard let jump, case let members = group(of: jump.row),
              let first = members.firstIndex(where: { $0.id == jump.row })
        else { return left }
        let turn = Self.rounds(of: Array(members[first...] + members[..<first]))
            .filter { !$0.isDone(in: done) }
        let rows = Set(members.map(\.id))
        return turn.filter { $0.wholeSet == jump.wholeSet }
            + turn.filter { $0.wholeSet != jump.wholeSet }
            + left.filter { !rows.contains($0.row) }
    }

    /// The set a workout does next, having logged `logged`: the first left (`setsLeft`), or nil
    /// once every one is logged. One rule for a relaunch, a jump, a row added or deleted
    /// mid-workout, and a sets count lowered under what is logged.
    public func nextSet(after logged: [LoggedSet], jump: PlannedSet? = nil) -> PlannedSet? {
        nextSet(notIn: done(logged), jump: jump)
    }

    /// The sets `logged` does, for `PlannedSet.isDone(in:)`: each one logged, and the whole of one
    /// with a side done as an exercise its row no longer is, as the Watch sends a side it logged
    /// before it heard of a swap. That exercise had the round, so the new one doesn't do it over.
    func done(_ logged: [LoggedSet]) -> Set<PlannedSet> {
        var done = Set(logged.map(\.planned))
        for set in logged where set.side != nil {
            if let row = exercises.first(where: { $0.id == set.row }),
               row.exercise.id != set.exerciseID
            {
                done.insert(set.planned.wholeSet)
            }
        }
        return done
    }

    func nextSet(notIn done: Set<PlannedSet>, jump: PlannedSet? = nil) -> PlannedSet? {
        setsLeft(notIn: done, jump: jump).first
    }

    /// What the key that logs `set` says, having logged `logged`: "Log last set" on the workout's
    /// last planned set, "Log left" or "Log right" on a side, and otherwise "Log set". Never the
    /// next exercise's name, which shows below.
    public func logText(for set: PlannedSet, after logged: [LoggedSet]) -> String {
        logText(for: set, done: done(logged))
    }

    func logText(for set: PlannedSet, done: Set<PlannedSet>) -> String {
        guard nextSet(notIn: done.union([set])) != nil else {
            return String(localized: "Log last set")
        }
        return switch set.side {
        case .left: String(localized: "Log left")
        case .right: String(localized: "Log right")
        case nil: String(localized: "Log set")
        }
    }

    /// How many of the row's sets are done, a set counting once every side of it is, out of
    /// its planned sets: what its set bars show. For a row done one side at a time, `sidesDone`
    /// is how many sides are logged of its first set not yet done, 0 or 1, which splits that
    /// set's bar; nil for any other row.
    public func progress(
        of row: WorkoutExercise.ID,
        logged: [LoggedSet],
    ) -> RowProgress {
        progress(of: row, done: done(logged))
    }

    func progress(of row: WorkoutExercise.ID, done: Set<PlannedSet>) -> RowProgress {
        guard let item = exercises.first(where: { $0.id == row }) else { return RowProgress() }
        let sidesIn = stride(from: 1, through: item.plan.sets, by: 1).map { round in
            item.sides.count { PlannedSet(row: row, round: round, side: $0).isDone(in: done) }
        }
        let sides = item.sides.count
        return RowProgress(
            done: sidesIn.count { $0 == sides },
            total: item.plan.sets,
            sidesDone: sides > 1 ? sidesIn.first { $0 < sides } ?? 0 : nil,
            doneSets: Set(sidesIn.indices.filter { sidesIn[$0] == sides }),
            halfSets: Set(sidesIn.indices.filter { sidesIn[$0] > 0 && sidesIn[$0] < sides }),
        )
    }

    /// Whether any set, or side of one, of the row is logged.
    public func isStarted(_ row: WorkoutExercise.ID, logged: [LoggedSet]) -> Bool {
        logged.contains { $0.row == row }
    }
}

extension WorkoutExercise {
    /// The sides each of its sets is done on: left then right for an exercise done one side at a
    /// time, else one with no side.
    var sides: [Side?] {
        exercise.isPerSide ? Side.allCases : [nil]
    }
}
