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
        let row = session.planned(by: id)
        let open = { (sheet: RowSheet) in
            closeHeartRate()
            session.openRowSheet(sheet)
        }
        return RailMenuItem.rowActions(
            jump: live?.offersJump(to: id) != true ? nil : {
                closeHeartRate()
                jump(to: id)
            },
            swap: row.flatMap(exerciseSwap) == nil ? nil : {
                open(RowSheet(id: id, opensSwapping: true))
            },
            customize: row == nil ? nil : { open(RowSheet(id: id, opensCustomizing: true)) },
            remove: row.map { row in { delete(row) } },
        )
    }
}
