import DesignSystem
import Session
import SwiftUI
import WorkoutStore

/// An exercise's sets in its sheet, as its row draws them while it is the current one
/// (`RowSets`). A tap on a logged one opens that set's own sheet over the exercise's.
struct SheetSets<SetSheet: View>: View {
    let progress: SetProgress
    let marks: [SetMark]
    /// A tap on a set, by its place in `marks`, which say whether one opens it.
    let open: (Int) -> Void
    @Binding var opened: SetOpening?
    @ViewBuilder let sheet: (SetOpening) -> SetSheet

    var body: some View {
        RowSets(progress: progress, marks: marks, open: open)
            .padding(.vertical, Spacing.sm)
            .sheet(item: $opened, content: sheet)
    }
}

extension WorkoutScreen {
    /// `item`'s sets in its sheet, where the workout lists them there
    /// (`LiveWorkout.listsSets(of:)`).
    @ViewBuilder
    func sheetSets(of item: WorkoutExercise) -> some View {
        if let live, live.listsSets(of: item.id) {
            SheetSets(
                progress: setProgress(
                    live.workout.progress(of: item.id, logged: live.workoutSession.sets),
                ),
                marks: setMarks(
                    of: item,
                    in: live,
                    inRounds: live.workout.goesInRounds(item.id),
                    resting: false,
                ),
                open: { openSetOver($0, of: item.id) },
                opened: Binding { session.rowSheet?.setOver } set: { session.openSetOver($0) },
                sheet: setSheet,
            )
        }
    }

    /// Opens the set at `index` of the exercise's sets, as they are now: the tap's closure may be
    /// from before the last log.
    private func openSetOver(_ index: Int, of id: WorkoutExercise.ID) {
        guard let live, let set = live.line(of: id).dropFirst(index).first?.set,
              let part = live.sheetParts(of: set).first else { return }
        session.openSetOver(session.opening(set, on: part))
    }
}
