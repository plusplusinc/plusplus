import Foundation

/// A workout under way as it was done today: an exercise swapped partway reads as two, the one
/// done and the one to do, and a superset it is in as two supersets. Worked out from the plan and
/// the sets logged, each of which holds the exercise it was done as, so nothing more is stored,
/// and the saved workout keeps one row for the exercise.
///
/// Its rows are parts: a run of one row's rounds, numbered from 1 in each. Screens read and hold
/// shown sets; what changes the workout takes real ones, which only the session passes it
/// (`planned(_:)`). An open part's sets share the row's id and not its rounds, so a shown set
/// that reached a write would log the wrong round: each write refuses a shown workout
/// (`LiveWorkout.isShown(_:)`).
public struct WorkoutParts: Equatable, Sendable {
    /// The workout to show, its parts as its rows: the workout itself where every set was done as
    /// its row's exercise.
    public let shown: LiveWorkout

    init(of live: LiveWorkout, knowing exercises: ExerciseList) {
        guard live.origin == nil, let parts = WorkoutPart.parts(of: live) else {
            self.init(showing: live)
            return
        }
        self.init(of: live, in: parts, knowing: exercises)
    }

    /// `live` as `parts` cut it.
    private init(
        of live: LiveWorkout,
        in parts: [WorkoutPart],
        knowing exercises: ExerciseList,
    ) {
        let rows = Dictionary(
            live.workout.exercises.map { ($0.id, $0) },
            uniquingKeysWith: { one, _ in one },
        )
        var shown = live
        shown.workout.exercises = parts.compactMap { part in
            rows[part.row].map { part.item(of: $0, in: live, knowing: exercises) }
        }
        let show = { (set: PlannedSet) in parts.shown(set) }
        shown.workoutSession.sets = live.workoutSession.sets.map { $0.shown(as: show($0.planned)) }
        shown.workoutSession.jump = shown.workoutSession.jump.map(show)
        shown.workoutSession.count = shown.workoutSession.count.map { $0.of(show($0.set)) }
        if let own = shown.workoutSession.ownNumbers {
            shown.workoutSession.ownNumbers?.set = show(own.set)
        }
        shown.origin = .split(live, parts, exercises)
        self.shown = shown
    }

    /// The workout's own rows and sets.
    private var real: LiveWorkout {
        shown.origin?.live ?? shown
    }

    /// None where the workout is shown as it is.
    private var parts: [WorkoutPart] {
        shown.origin?.parts ?? []
    }

    /// Whether any exercise reads as more than the one its row is.
    public var isSplit: Bool {
        shown.origin != nil
    }

    /// The workout's own set that `set`, a shown one, is.
    public func planned(_ set: PlannedSet) -> PlannedSet {
        guard let part = parts.part(set.row) else { return set }
        return PlannedSet(row: part.row, round: part.first - 1 + set.round, side: set.side)
    }

    /// Where `set`, one of the workout's own, is shown.
    public func shown(_ set: PlannedSet) -> PlannedSet {
        parts.shown(set)
    }

    /// The exercise `set`, one of the workout's own, was done as, or is to be; nil for a row gone.
    public func exerciseID(of set: PlannedSet) -> Exercise.ID? {
        let row = shown(set).row
        return shown.workout.exercises.first { $0.id == row }?.exercise.id
    }

    /// The workout's own row that `id`, a shown one, is a part of.
    func row(of id: WorkoutExercise.ID) -> WorkoutExercise.ID {
        parts.part(id)?.row ?? id
    }

    /// Whether `id`, a shown row, is its exercise as the workout plans it, the one an edit
    /// changes: false for a part already done as another exercise, or before one that was.
    public func isOpen(_ id: WorkoutExercise.ID) -> Bool {
        parts.part(id)?.isOpen ?? true
    }

    /// The open part whose plan the sheet of `id`, a shown row, edits: itself, or, for a part of
    /// its row's exercise with a set left before one already done, as an earlier set taken back
    /// leaves, that exercise's open one. Nil for a part with nothing left to do, whose sheet has
    /// its sets alone.
    public func planned(by id: WorkoutExercise.ID) -> WorkoutExercise.ID? {
        guard let part = parts.part(id) else { return id }
        let isLeft = part.isPresent && !shown.finishedRows.contains(id)
        return part.isOpen || isLeft ? part.row : nil
    }

    /// Whether each set of a row in both is shown where `other` shows it. Where not, as after a
    /// swap that splits an exercise, a swap back that joins it, or a set taken back, a set or a
    /// row held from before may name another now.
    public func placesSets(as other: Self) -> Bool {
        let (places, others) = (places, other.places)
        return places.allSatisfy { row, parts in others[row].map { $0 == parts } ?? true }
    }

    /// Whether `row`, one of the workout's own, reads as fewer exercises than in `before`, as
    /// swapped back with no set done as the other.
    public func joins(_ row: WorkoutExercise.ID, since before: Self) -> Bool {
        (places[row]?.count ?? 1) < (before.places[row]?.count ?? 1)
    }

    /// The round each part of a row starts at, by row.
    private var places: [WorkoutExercise.ID: [WorkoutExercise.ID: Int]] {
        guard isSplit else {
            return Dictionary(
                real.workout.exercises.map { ($0.id, [$0.id: 1]) },
                uniquingKeysWith: { one, _ in one },
            )
        }
        return parts.reduce(into: [:]) { $0[$1.row, default: [:]][$1.id] = $1.first }
    }

    /// The workout's own taps and facts for `action`, one on shown sets and rows.
    public func planned(_ action: LiveWorkoutAction) -> LiveWorkoutAction {
        action.mapped(set: planned) { row(of: $0) }
    }

    /// `action`, one on the workout's own sets and rows, as the screen showing the parts hears
    /// it: a jump goes to the part its row's first set left is in.
    public func shown(_ action: LiveWorkoutAction) -> LiveWorkoutAction {
        action.mapped(set: shown) { row in
            real.firstLeft(of: row).map { shown($0).row } ?? row
        }
    }

    /// The same parts with `held` in its row's place, as a screen draws them that has yet to show
    /// the swap that row had: its words and its rest are the old exercise's, and its rounds are
    /// cut where the swap cut them.
    public func drawing(_ held: WorkoutExercise?) -> Self {
        guard held != nil else { return self }
        var drawn = real
        drawn.workout = drawn.workout.drawing(held)
        return shown.origin.map { Self(of: drawn, in: $0.parts, knowing: $0.exercises) }
            ?? Self(showing: drawn)
    }

    /// `live` as it is.
    private init(showing live: LiveWorkout) {
        shown = live
    }

    /// `id`, a part with its exercise's sheet (`planned(by:)`), as that edits it: its own sets
    /// first, numbered as it shows them, then those of its exercise's later parts, with the row's
    /// rest and superset. Its sets stop short of taking a later part whole, which would take the
    /// sheet's part with it, and where the row's would, and an open part takes no more where
    /// one would be a part of its own (`endsAsAnother(_:)`), as the sheet would move there. Nil for
    /// a part that plans nothing.
    public func editable(_ id: WorkoutExercise.ID) -> WorkoutExercise? {
        guard let part = parts.part(id) else {
            return shown.workout.exercises.first { $0.id == id }
        }
        guard planned(by: id) != nil,
              let row = real.workout.exercises.first(where: { $0.id == part.row })
        else { return nil }
        let rounds = rounds(from: part)
        let last = parts.first { $0.row == part.row && $0.isOpen }?.count ?? rounds.count
        var item = WorkoutExercise(
            id: id,
            exercise: row.exercise,
            plan: row.plan.picking(rounds),
            supersetID: row.supersetID,
            roundRest: row.roundRest,
            sectionID: row.sectionID,
        )
        let elsewhere = row.plan.sets - rounds.count
        let most = part.isOpen && endsAsAnother(row) ? 0 : PlanLimits.sets.upperBound - elsewhere
        item.setRange = (rounds.count - last + 1) ... max(most, rounds.count)
        return item
    }

    /// Whether `row`'s last round, or a partner's, was done as an exercise swapped out since: a
    /// round added is then a part of its own.
    private func endsAsAnother(_ row: WorkoutExercise) -> Bool {
        real.workout.exercises.contains { other in
            (other.id == row.id || row.supersetID != nil && other.supersetID == row.supersetID)
                && parts.last { $0.row == other.id }?.isPresent == false
        }
    }

    /// The row's rounds the sheet of `part` edits, in the order it numbers them.
    private func rounds(from part: WorkoutPart) -> [Int] {
        parts.filter { $0.row == part.row && $0.isPresent && $0.first >= part.first }
            .flatMap(\.rounds)
    }

    /// The workout's own row with an edit of a part in it: a set added to the part is one more on
    /// the row, and every set the part's sheet doesn't have keeps its numbers.
    public func storing(_ edited: WorkoutExercise) -> WorkoutExercise? {
        guard let part = parts.part(edited.id) else { return edited }
        guard let base = editable(edited.id),
              var row = real.workout.exercises.first(where: { $0.id == part.row })
        else { return nil }
        row.plan = row.plan.taking(edited.plan, since: base.plan, at: rounds(from: part))
        return row
    }
}

/// What a shown workout was worked out from. Indirect, so a workout can hold another.
indirect enum LiveWorkoutOrigin: Equatable, Sendable {
    case split(LiveWorkout, [WorkoutPart], ExerciseList)

    var live: LiveWorkout {
        switch self {
        case let .split(live, _, _): live
        }
    }

    var parts: [WorkoutPart] {
        switch self {
        case let .split(_, parts, _): parts
        }
    }

    /// What an exercise no longer on a row is looked up in.
    var exercises: ExerciseList {
        switch self {
        case let .split(_, _, exercises): exercises
        }
    }
}

extension LiveWorkout {
    /// The workout as it was done today (`WorkoutParts`): itself where no exercise was swapped
    /// partway, and for one already shown by parts.
    public var parts: WorkoutParts {
        parts(knowing: .builtIn)
    }

    /// The same, with what an exercise done before a swap holds looked up in `exercises`: a set
    /// logged doesn't say whether its weight was in each hand. The Watch has only the built-ins.
    public func parts(knowing exercises: ExerciseList) -> WorkoutParts {
        WorkoutParts(of: self, knowing: exercises)
    }

    /// The workout with `workoutSession`, one with its own sets, as the one End took: shown by its
    /// parts where this is.
    func showing(_ workoutSession: WorkoutSession) -> LiveWorkout {
        let taken = LiveWorkout(
            workout: origin?.live.workout ?? workout,
            workoutSession: workoutSession,
        )
        return taken.shownAgain(as: self)
    }

    /// This workout, one with its own sets, by its parts where `shown`, made from it before a
    /// change, is, and by what that one knew.
    func shownAgain(as shown: LiveWorkout) -> LiveWorkout {
        shown.origin.map { parts(knowing: $0.exercises).shown } ?? self
    }

    /// Whether this is a workout as shown, its rows its parts, which nothing may change: a
    /// write's guard. Its sets are not the workout's own, so a log of one would be another set's.
    func isShown(_ write: StaticString = #function) -> Bool {
        guard origin != nil else { return false }
        assertionFailure("\(write) takes the workout's own sets, not the shown ones")
        return true
    }

    /// What is left to do once `done` is, from where the person jumped (`Workout.setsLeft`). The
    /// workout's own order on one shown by its parts too: a jump goes on round its superset past
    /// a swap.
    func setsLeft(notIn done: Set<PlannedSet>) -> [PlannedSet] {
        guard let origin else { return workout.setsLeft(notIn: done, jump: workoutSession.jump) }
        return origin.live.setsLeft(notIn: Set(done.map(parts.planned))).map(parts.shown)
    }

    /// This workout, shown by its parts, with the newest of its own sets hidden as its shown ones
    /// are (`hiding(_:)`), cut as it was.
    mutating func hideInOrigin(_ unshown: [PlannedSet]) {
        guard let origin else { return }
        self.origin = .split(
            origin.live.hiding(unshown.map(parts.planned)),
            origin.parts,
            origin.exercises,
        )
    }

    /// Whether `id` is a part of an exercise with a set of its own done, in this part or another,
    /// as a superset's other exercise is once its partner was swapped.
    func goesOn(_ id: WorkoutExercise.ID) -> Bool {
        guard let origin, let part = origin.parts.part(id) else { return false }
        return origin.live.workoutSession.sets.contains {
            $0.row == part.row && $0.exerciseID == part.exerciseID
        }
    }

    /// The rows done once, which nothing repeats (`Workout.doneOnce`), but for the rounds of a
    /// superset that goes on past a swap: each part of it is drawn as the superset it is of.
    public var doneOnce: Set<WorkoutExercise.ID> {
        guard let origin else { return workout.doneOnce }
        let going = origin.parts.filter {
            $0.supersetID != nil && origin.live.workout.goesInRounds($0.row)
        }
        return workout.doneOnce.subtracting(going.map(\.id))
    }

    /// Whether `id`'s place reads as a round, as its superset's loop is drawn (`doneOnce`): a part
    /// of one round of a superset that goes on past a swap is "Round 1 of 1", where a superset
    /// planned for one is "Set 1 of 1" (`Workout.goesInRounds(_:)`).
    public func goesInRounds(_ id: WorkoutExercise.ID) -> Bool {
        workout.isInSuperset(id) && !doneOnce.contains(id)
    }
}

extension LiveWorkoutAction {
    /// This with its set, or its row, as `set` and `row` have it.
    fileprivate func mapped(
        set: (PlannedSet) -> PlannedSet,
        row: (WorkoutExercise.ID) -> WorkoutExercise.ID,
    ) -> Self {
        switch self {
        case let .log(planned, done): .log(set(planned), done: done)
        case let .change(planned, numbers, part): .change(set(planned), to: numbers, only: part)
        case let .unlog(planned): .unlog(set(planned))
        case let .beginCount(count): .beginCount(count.of(set(count.set)))
        case let .jump(id): .jump(to: row(id))
        case .skipRest, .extendRest, .extendCount, .pause, .resume, .finish, .discard: self
        }
    }
}

extension SetCount {
    /// This count as `set`'s.
    fileprivate func of(_ set: PlannedSet) -> Self {
        Self(set: set, startClock: startClock, added: added)
    }
}
