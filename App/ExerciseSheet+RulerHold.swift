import DesignSystem
import SwiftUI
import WorkoutStore

/// The sheet's values while a ruler moves: held in the sheet (`RulerHold`), written to the
/// workout as the finger lifts and as the ruler rests.
extension ExerciseSheet {
    /// The row as shown. A change lands in the hold while a ruler moves, in the workout at once
    /// otherwise.
    var held: Binding<WorkoutExercise> {
        Binding { hold.row(over: item) } set: { changed in
            if let changed = hold.change(changed, stored: hold.current(item)) {
                item = changed
            }
        }
    }

    func number(of part: SheetPart) -> Double {
        switch part {
        case let .plan(plan): held.wrappedValue.amount(of: plan)
        case .heartRate: 0
        case .restAfterRound: rounds.map { Double(roundRestHold.shown(Int($0.seconds()))) } ?? 0
        }
    }

    /// Whether a rest part is automatic, as a switch; nil for a part that isn't a rest. The
    /// switch animates the value and its tag as it goes.
    func isAuto(_ part: SheetPart) -> Binding<Bool>? {
        switch part {
        case .plan(.rest): held.isRestAuto.animation(.quickChange)
        case .restAfterRound: roundsAuto?.animation(.quickChange)
        case .plan, .heartRate: nil
        }
    }

    /// A superset's Auto, off from a drag's first tick, as a rest set by hand is.
    private var roundsAuto: Binding<Bool>? {
        rounds.map { rounds in
            Binding {
                roundRestHold.edit == nil && rounds.isAuto.wrappedValue
            } set: { isAuto in
                writeHeldRoundRest()
                rounds.isAuto.wrappedValue = isAuto
            }
        }
    }

    /// A superset's rest stepped by − or +, landing on what its ruler holds mid-flick, which the
    /// changed value then ends.
    func stepRoundRest(_ key: StepKey) {
        writeHeldRoundRest()
        rounds?.step(StepDirection(key))
    }

    /// Writes what the superset's rest ruler holds now, and lets it go.
    private func writeHeldRoundRest() {
        if let edit = roundRestHold.take() {
            rounds?.set(edit.to)
        }
    }

    /// Writes what a drag has changed as it lifts and as the ruler rests, then tells
    /// `onRulerMotion`, whose lift saves at once. Only what the drag changed is written.
    func rulerMoved(_ motion: RulerMotion) {
        if let row = hold.move(motion, over: item) {
            item = row
        }
        if let edit = roundRestHold.move(motion), let rounds,
           rounds.isAuto.wrappedValue || Int(rounds.seconds()) != edit.to
        {
            roundRestHold.wrote(edit.to, over: Int(rounds.seconds()))
            rounds.set(edit.to)
        }
        onRulerMotion(motion)
    }
}

/// A row held while a ruler moves, by the exercise's sheet and a set's own (`SetSheet`).
extension RulerHold<WorkoutExercise> {
    /// The row to show: as stored, with what a moving ruler has changed in its plan over it.
    func row(over stored: WorkoutExercise) -> WorkoutExercise {
        var row = current(stored)
        row.plan = edit?.plan(over: row.plan) ?? row.plan
        return row
    }

    /// The row to write as the ruler moves (`move(_:)`), over the row as `stored` then; nil when
    /// the drag changes nothing of it.
    mutating func move(_ motion: RulerMotion, over stored: WorkoutExercise) -> WorkoutExercise? {
        // The last write may not be back yet: a value returned to where the drag began still
        // counts.
        let before = current(stored)
        guard let plan = move(motion)?.plan(over: before.plan), plan != before.plan
        else { return nil }
        var row = before
        row.plan = plan
        wrote(row, over: stored)
        return row
    }
}

extension RulerHold<WorkoutExercise>.Edit {
    /// The stored plan with what this changed over it: the row may have changed under a drag, a
    /// set logged or a number turned on the Watch, the exercise stored anew by its note or
    /// Customize.
    func plan(over stored: ExercisePlan) -> ExercisePlan {
        stored.merging(to.plan, since: from.plan)
    }
}
