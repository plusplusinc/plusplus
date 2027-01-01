import DesignSystem
import Session
import SwiftUI
import WorkoutStore

/// An exercise's sets in its sheet, as its row draws them while it is the current one
/// (`RowSets`). A tap on a logged one opens that set's own sheet over the exercise's.
struct SheetSets<SetSheet: View>: View {
    let progress: SetProgress
    let marks: [SetMark]
    /// What a tap on each set opens, by its place in `marks`, which say whether one does.
    let openings: [SetOpening]
    @ViewBuilder let sheet: (SetOpening) -> SetSheet

    @State private var opened: Opened?

    private struct Opened: Identifiable {
        let id = UUID()
        let index: Int
    }

    var body: some View {
        RowSets(progress: progress, marks: marks) { index in
            opened = Opened(index: index)
        }
        .padding(.vertical, Spacing.sm)
        .sheet(item: $opened) { opened in
            // Read as it is now, not at the tap, whose closure may be from before the last log.
            openings.dropFirst(opened.index).first.map(sheet)
        }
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
                openings: live.line(of: item.id).map { line in
                    let set = line.set ?? PlannedSet(row: item.id, round: line.round, side: nil)
                    return SetOpening(set: set, part: live.sheetParts(of: set).first ?? .target)
                },
                sheet: { setSheet($0, of: item.id) },
            )
        }
    }
}
