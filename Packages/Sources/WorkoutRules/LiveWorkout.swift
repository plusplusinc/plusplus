import Foundation
import OSLog

/// A workout in progress: its plan and what is logged so far. It answers where it is (the set
/// to do next, its exercise, whether it is done, which rows are finished, which show their
/// bars) and what logging a set leads to. The workout is the one on screen, edits
/// included, so a row added, moved, or deleted mid-workout counts at once.
public struct LiveWorkout: Equatable, Sendable {
    public var workout: Workout
    public var workoutSession: WorkoutSession
    /// The workout this one shows as it was done today (`WorkoutParts`); nil on the workout itself,
    /// the only one that changes.
    var origin: LiveWorkoutOrigin?

    public init(workout: Workout, workoutSession: WorkoutSession) {
        self.workout = workout
        self.workoutSession = workoutSession
    }

    /// The set it does next: the first left to do (`Workout.setsLeft`), from where the person
    /// jumped, if they did. None once every one is logged.
    public var currentSet: PlannedSet? {
        setsLeft(notIn: done).first
    }

    /// The sets done (`Workout.done(_:)`), where this shows them: told by the workout's own rows,
    /// since a part done before a swap is the exercise it was done as.
    var done: Set<PlannedSet> {
        guard let origin else { return workout.done(workoutSession.sets) }
        return Set(origin.live.done.map(origin.parts.shown))
    }

    /// How far a row is through its sets (`Workout.progress(of:logged:)`).
    public func progress(of row: WorkoutExercise.ID) -> RowProgress {
        workout.progress(of: row, done: done)
    }

    /// The exercise it is on: the row of the set it does next.
    public var currentExercise: WorkoutExercise? {
        currentSet.flatMap { set in workout.exercises.first { $0.id == set.row } }
    }

    /// Whether every planned set is logged, so what is left is to finish it. Never on a workout
    /// with no exercises, which has nothing to finish.
    public var isDone: Bool {
        !workout.exercises.isEmpty && currentSet == nil
    }

    /// The sets done, and the total: those done plus those left. A left and right pair is one
    /// set, done once both sides are, as Log counts it (`WorkoutSession.setsDone`). A set done
    /// keeps its credit when its exercise is removed or its sets lowered, so the count never
    /// passes the total, and reaches it only once every set is done. The one count the workout
    /// screen, the Watch's time page, and its finish page read.
    public var setsTally: (done: Int, total: Int) {
        let done = done
        // Disjoint from the sets done: a set left has neither its whole nor every side logged.
        let left = Set(workout.setOrder.lazy.filter { !$0.isDone(in: done) }.map(\.wholeSet))
        let count = workoutSession.setsDone
        return (count, count + left.count)
    }

    /// `setsTally` in the one wording the Watch's time page and the workout screen share:
    /// "2 of 9 sets".
    public func setsText(locale: Locale = .current) -> String {
        let (done, total) = setsTally
        return "\(done.localized(locale)) of \(counted(total, "set", "sets", locale: locale))"
    }

    /// The rows with every set logged, whose nodes show them done. Never a row with none
    /// planned.
    public var finishedRows: Set<WorkoutExercise.ID> {
        let done = done
        return Set(workout.exercises.lazy.map(\.id).filter { id in
            let progress = workout.progress(of: id, done: done)
            return progress.total > 0 && progress.done == progress.total
        })
    }

    /// The set bars a row shows: on the current exercise always, from its first set; on any other
    /// only once started and until finished, where its node shows it done. Nil for none. A part of
    /// an exercise started in the part before is started too (`goesOn(_:)`).
    public func bars(of id: WorkoutExercise.ID) -> RowProgress? {
        let progress = progress(of: id)
        let isStarted = workout.isStarted(id, logged: workoutSession.sets) || goesOn(id)
        guard id == currentSet?.row || isStarted && progress.done < progress.total
        else { return nil }
        return progress
    }

    /// Whether a row at `progress` keeps its bars through a rest before a set of `next`: the next
    /// exercise, not begun, is a row like any other until it grows.
    public func keepsBars(
        _ progress: RowProgress,
        of id: WorkoutExercise.ID,
        restingTo next: WorkoutExercise.ID?,
    ) -> Bool {
        id != next || progress.done > 0 || goesOn(id)
    }

    /// What the key that logs the current set says ("Log set", "Log left", "Log last set"). None
    /// once every set is logged.
    public var logText: String? {
        currentSet.map { workout.logText(for: $0, done: done) }
    }

    /// What logging `set` leads to, from where the workout is, with `earlier` logged first, as a
    /// set's first side is before its second.
    public func step(logging set: PlannedSet, after earlier: [PlannedSet] = []) -> Step {
        let done = done.union(earlier).union([set])
        return setsLeft(notIn: done).first.map { step(from: set, to: $0) } ?? .last
    }

    /// What going on from `set` to `next` is.
    func step(from set: PlannedSet, to next: PlannedSet) -> Step {
        guard next.row != set.row else { return .nextSet }
        let rows = workout.exercises.map(\.id)
        // A set of a row the workout no longer has, as one deleted as it was logged, moves on.
        guard let nextIndex = rows.firstIndex(of: next.row),
              let setIndex = rows.firstIndex(of: set.row)
        else {
            Logger.rules.error("A set was logged for a row the workout doesn't have")
            return .nextExercise(to: next, way: .onward)
        }
        let isBack = nextIndex < setIndex
        let way: MoveWay = if !isBack {
            .onward
        } else if next.round > set.round, workout.group(of: set.row).contains(where: {
            $0.id == next.row
        }) {
            .backIntoLaterRound
        } else {
            .back
        }
        return .nextExercise(to: next, way: way)
    }

    /// The workout as it stood before its newest logged sets, while each is in `unshown`: logged
    /// and stored, but not yet drawn. Only from the end, so a set counts as unshown only while
    /// no set it doesn't hold was logged after it. The set that is current again holds its
    /// numbers as done as its own, so it reads as it was logged, not as its plan.
    public func hiding(_ unshown: [PlannedSet]) -> Self {
        guard !unshown.isEmpty else { return self }
        var hidden = self
        while let last = hidden.workoutSession.sets.last, unshown.contains(last.planned) {
            hidden.workoutSession.sets.removeLast()
            // As a change would hold them: only where they differ from those it follows.
            let followed = row(of: last.planned)
                .map { hidden.numbersFollowed(by: last.planned, of: $0) }
            hidden.workoutSession.ownNumbers = SetOwnNumbers(
                set: last.planned,
                numbers: last.numbers,
                over: followed ?? last.plannedNumbers,
            )
        }
        hidden.hideInOrigin(unshown)
        return hidden
    }
}

extension LiveWorkout {
    /// What logging a set leads to.
    public enum Step: Equatable, Sendable {
        /// The next set is on the same exercise.
        case nextSet
        /// On to another exercise, at `to`, the way `way` goes.
        case nextExercise(to: PlannedSet, way: MoveWay)
        /// The last planned set: nothing follows.
        case last
    }

    /// What follows a set, as its caption line's end says it: "last set" on the workout's last,
    /// "next rest 1:00" where a rest will run after it.
    public enum Follower: Equatable, Sendable {
        case lastSet
        case rest(seconds: Int)
    }

    /// What follows `set` once logged, with `earlier` logged first: the workout's end, or the
    /// rest that will run (`restLength(after:leadingTo:)`), never one of 0 s; nil for neither.
    public func follower(of set: PlannedSet, after earlier: [PlannedSet] = []) -> Follower? {
        let step = step(logging: set, after: earlier)
        guard step != .last else { return .lastSet }
        let length = restLength(after: set, leadingTo: step)
        return length > 0 ? .rest(seconds: length) : nil
    }
}

/// Which way a move from one exercise to another goes. Three cases, not two flags, since a move
/// that starts a round always goes back.
public enum MoveWay: Equatable, Sendable {
    /// To a row below the one left.
    case onward
    /// To a row above the one left, round a superset's loop or to a row moved above, holding no
    /// round: in the same round, or out of a rest (`LiveWorkoutPhase.endRest`).
    case back
    /// Back to a superset's member, in a later round.
    case backIntoLaterRound

    /// Whether the next row is above the one left.
    public var isBack: Bool {
        self != .onward
    }

    /// Whether the move goes back to a superset's member in a later round.
    public var startsRound: Bool {
        self == .backIntoLaterRound
    }
}
