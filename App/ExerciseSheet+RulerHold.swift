import DesignSystem
import SwiftUI
import WorkoutStore

/// The sheet's values while a ruler moves: held in the sheet (`RulerHold`), written to the
/// workout as the finger lifts and as the ruler rests.
extension ExerciseSheet {
    /// The row as shown: the row as stored, with what a moving ruler has changed in its plan
    /// over it. A change lands in the hold while a ruler moves, in the workout at once otherwise.
    var held: Binding<WorkoutExercise> {
        Binding {
            var row = hold.current(item)
            row.plan = plan(with: hold.edit)
            return row
        } set: { changed in
            if let changed = hold.change(changed, stored: hold.current(item)) {
                item = changed
            }
        }
    }

    /// The stored plan with what `edit` changed over it: the row may have changed under a drag,
    /// a set logged on the Watch, the exercise stored anew by its note or Customize.
    private func plan(with edit: RulerHold<WorkoutExercise>.Edit?) -> ExercisePlan {
        let plan = hold.current(item).plan
        guard let edit else { return plan }
        return plan.merging(edit.to.plan, since: edit.from.plan)
    }

    func number(of part: SheetPart) -> Double {
        switch part {
        case let .plan(plan): held.wrappedValue.amount(of: plan)
        case .restAfterRound: rounds.map { Double(roundRestHold.shown(Int($0.seconds()))) } ?? 0
        }
    }

    /// Whether a rest part is automatic, as a switch; nil for a part that isn't a rest. The
    /// switch animates the value and its tag as it goes.
    func isAuto(_ part: SheetPart) -> Binding<Bool>? {
        switch part {
        case .plan(.rest): held.isRestAuto.animation(.quickChange)
        case .restAfterRound: roundsAuto?.animation(.quickChange)
        case .plan: nil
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
        if let edit = hold.move(motion) {
            let plan = plan(with: edit)
            if plan != item.plan {
                var row = item
                row.plan = plan
                hold.wrote(row, over: item)
                item = row
            }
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
