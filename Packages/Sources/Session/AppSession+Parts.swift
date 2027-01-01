import Foundation
import WorkoutStore

/// The workout in progress as it was done today (`WorkoutParts`), and every change a screen
/// showing it makes. Screens hold shown sets and rows alone, and each method here finds the
/// workout's own before anything is sent (`send(_:at:)`), so this is the one place the two meet.
/// The Watch's actions come as the workout's own (`receive(_:at:)`).
extension AppSession {
    /// Nil with no workout in progress, whose rows are then the workout's own.
    public var parts: WorkoutParts? {
        live?.parts(knowing: exercises)
    }

    /// The row whose plan the sheet of `id`, a shown one, edits (`WorkoutParts.planned(by:)`).
    public func planned(by id: WorkoutExercise.ID) -> WorkoutExercise.ID? {
        parts.map { $0.planned(by: id) } ?? id
    }

    /// Sends `action`, one on shown sets and rows, as the workout's own.
    private func send(shown action: LiveWorkoutAction, at now: Date) {
        send(.did(parts?.planned(action) ?? action), at: now)
    }

    /// Logs `set`, a shown one, at the numbers its row plans now, or a timed set at the time its
    /// count has run (`LiveWorkout.logging`). Only the current set: a jump, or a set taken back,
    /// may have moved on since the key that sent it was drawn, and it would log the exercise
    /// left. The Watch's logs come another way, and are all kept.
    public func log(_ set: PlannedSet, at now: Date = .now) {
        guard parts?.shown.currentSet == set else { return }
        send(shown: .log(set), at: now)
    }

    /// Goes to the first set not done of the exercise `row` shows, logging nothing
    /// (`LiveWorkout.jumping(to:at:)`).
    public func jump(to row: WorkoutExercise.ID, at now: Date = .now) {
        send(shown: .jump(to: row), at: now)
    }

    /// Takes back `set`, a logged one as shown, and with no side, both its sides
    /// (`LiveWorkout.unlogging(_:at:)`).
    public func unlog(_ set: PlannedSet, at now: Date = .now) {
        send(shown: .unlog(set), at: now)
    }

    /// `set`, a shown one, for a sheet to open on `part` and hold.
    public func opening(_ set: PlannedSet, on part: PlanPart) -> SetOpening {
        let own = parts?.planned(set) ?? set
        return SetOpening(set: own, exerciseID: parts?.exerciseID(of: own), part: part)
    }

    /// The set `opening` holds, as it is shown now.
    public func set(of opening: SetOpening) -> PlannedSet {
        parts?.shown(opening.set) ?? opening.set
    }

    /// Changes the set `opening` holds, or its `side`, to `numbers`: a logged set's numbers as
    /// done, or what the set whose turn it is will be logged at (`LiveWorkoutAction.change`). The
    /// row's plan stays. Nothing once the set is another exercise's, as when the Watch logged it
    /// before hearing of the swap, so a ruler still coasting as its sheet closes leaves that
    /// one's numbers alone.
    public func change(
        _ opening: SetOpening,
        side: Side?,
        to numbers: SetNumbers,
        at now: Date = .now,
    ) {
        guard holds(opening) else { return }
        let set = PlannedSet(row: opening.set.row, round: opening.set.round, side: side)
        send(.did(.change(set, to: numbers)), at: now)
    }

    /// Whether `opening`'s set is still the exercise it was opened as.
    private func holds(_ opening: SetOpening) -> Bool {
        parts?.exerciseID(of: opening.set) == opening.exerciseID
    }

    /// Opens a set's own sheet over the row's sheet it was tapped in, or with nil closes it.
    public func openSetOver(_ opening: SetOpening?) {
        rowSheet?.setOver = opening
    }

    /// Closes an open sheet with nothing left to show: a set's, gone to another exercise, or an
    /// exercise's whose row is gone, as a set logged late on the Watch, or one taken back, leaves
    /// them where that was the last of the exercise.
    public func closeSheetGone() {
        guard let parts, let sheet = rowSheet else { return }
        if let over = sheet.setOver, !holds(over) {
            openSetOver(nil)
        }
        let stays = sheet.set.map(holds)
            ?? parts.shown.workout.exercises.contains { $0.id == sheet.id }
        if !stays {
            closeRowSheet()
        }
    }

    /// Saves `row`, a shown one as edited, in the workout `id`, as `edit(_:to:storing:)` does an
    /// edit of the whole: an exercise shown in parts takes it as an edit of the sets it has left
    /// (`WorkoutParts.storing(_:)`). Nothing for a part already done, which plans none.
    public func edit(
        _ id: Workout.ID,
        row: WorkoutExercise,
        storing: (() -> Void) -> Void = { $0() },
    ) {
        guard let own = parts.map({ $0.storing(row) }) ?? row else { return }
        var edited = current
        edited.update(own)
        edit(id, to: edited, storing: storing)
    }
}
