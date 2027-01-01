import Foundation

/// Rounds of a row logged as an exercise it no longer is.
public struct DoneAsOther: Equatable, Sendable {
    public let exerciseID: Exercise.ID
    /// The name they were logged with, as Log reads it.
    public let name: String
    /// In the order logged. One done a side at a time can be in another exercise's too.
    public internal(set) var rounds: [Int]

    /// Them in words, for the exercise's sheet: "Set 1 done as Push-up", "Rounds 1 and 2 done as
    /// Push-up".
    public func text(inRounds: Bool, locale: Locale = .current) -> String {
        let word = WorkoutExercise.progressWord(inRounds: inRounds) + (rounds.count == 1 ? "" : "s")
        let numbers = rounds.sorted().map { $0.localized(locale) }
            .formatted(.list(type: .and).locale(locale))
        return "\(word) \(numbers) done as \(name)"
    }
}

/// A workout under way whose row was given another exercise (`Workout.swap(_:for:in:)`).
extension LiveWorkout {
    /// `set` as logged, where it, or with no side a side of it, was done as an exercise its row
    /// no longer is; nil for one done as the row's own, not logged, or of a row gone.
    public func doneAsAnother(_ set: PlannedSet) -> LoggedSet? {
        guard let row = row(of: set) else { return nil }
        return workoutSession.loggedSets(doing: set).first { $0.exerciseID != row.exercise.id }
    }

    /// The rounds of `row` done as other exercises than it is now, each exercise once, in the
    /// order first logged. Empty for a row never swapped, swapped back, or gone.
    public func doneAsOthers(in row: WorkoutExercise.ID) -> [DoneAsOther] {
        guard let exercise = workout.exercises.first(where: { $0.id == row })?.exercise
        else { return [] }
        return workoutSession.sets.filter { $0.row == row && $0.exerciseID != exercise.id }
            .reduce(into: []) { others, set in
                guard let index = others.firstIndex(where: { $0.exerciseID == set.exerciseID })
                else {
                    others.append(DoneAsOther(
                        exerciseID: set.exerciseID,
                        name: set.exerciseName ?? "Exercise",
                        rounds: [set.round],
                    ))
                    return
                }
                if !others[index].rounds.contains(set.round) {
                    others[index].rounds.append(set.round)
                }
            }
    }

    /// `set`, one its sheet steps (`setsToStep(in:)`), done as another exercise than its row's
    /// now, to put right by the exercise it was done as, as Log does (`ReviewedSet.editable`):
    /// that one's weight, or none. Nil for one not done as another, or where nothing can be put
    /// right, as with that exercise deleted.
    public func editableAsDone(_ set: PlannedSet, in list: ExerciseList) -> EditableSet? {
        guard let done = doneAsAnother(set) else { return nil }
        return workoutSession.loggedExercises(in: list)
            .first { $0.id == done.exerciseID }?
            .sets().lazy.flatMap(\.editable).first { $0.id == set }
    }

    /// Whether `row` can be given another exercise: while it has a set left for that to be done,
    /// but not with one side of a set done, which the other side finishes as the same exercise;
    /// and, of an exercise shown in parts, by the one its plan's edits go to.
    public func offersSwap(of row: WorkoutExercise.ID) -> Bool {
        !finishedRows.contains(row) && parts.isOpen(row)
            && workout.progress(of: row, logged: workoutSession.sets).halfSets.isEmpty
    }

    /// The workout session with the rest running at `now` as long as it was, where `edited` gives
    /// a row another exercise and with it another automatic rest: the person is resting from the
    /// set they did. One that rests none ends it, as a rest set to none does.
    func holdingRest(for edited: Workout, at now: Date) -> WorkoutSession {
        guard !workout.rowsSwapped(in: edited).isEmpty,
              case let .resting(rest) = situation(at: now)
        else { return workoutSession }
        let gap = LiveWorkout(workout: edited, workoutSession: workoutSession).restGap
        guard gap > 0 else { return workoutSession }
        var held = workoutSession
        held.sets[held.sets.count - 1].restAdjustment = rest.length - gap
        return held
    }
}
