import DesignSystem
import Session
import SwiftUI
import WorkoutStore

/// The menu a hold on a row opens, before a drag from there moves it (`Rail`).
extension WorkoutScreen {
    /// What the More menu of the row's sheet does, in the same order, without opening it first,
    /// which is how VoiceOver reaches them. Of an exercise in parts, as there, it acts on the
    /// exercise's row (`AppSession.planned(by:)`), and a part with nothing left to do, whose sheet
    /// has its sets alone, has only the jump, where there is one.
    func rowMenu(of id: WorkoutExercise.ID) -> [RailMenuItem] {
        var items: [RailMenuItem] = []
        if live?.offersJump(to: id) == true {
            items.append(RailMenuItem("Jump to here", systemImage: "arrow.right.circle") {
                closeHeartRate()
                jump(to: id)
            })
        }
        guard let row = session.planned(by: id) else { return items }
        if exerciseSwap(of: row) != nil {
            items.append(RailMenuItem("Swap exercise…", systemImage: "arrow.left.arrow.right") {
                closeHeartRate()
                session.openRowSheet(RowSheet(id: id, opensSwapping: true))
            })
        }
        items.append(RailMenuItem("Customize…", systemImage: "slider.horizontal.3") {
            closeHeartRate()
            session.openRowSheet(RowSheet(id: id, opensCustomizing: true))
        })
        items.append(RailMenuItem("Remove", systemImage: "minus.circle", isDestructive: true) {
            delete(row)
        })
        return items
    }
}
