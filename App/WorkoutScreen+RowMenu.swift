import DesignSystem
import Session
import SwiftUI
import WorkoutStore

/// The menu a hold on a row opens, and the move a drag from there makes (`Rail`).
extension WorkoutScreen {
    /// What the More menu of the row's sheet does, in the same order, without opening it first,
    /// which is how VoiceOver reaches them. Of an exercise in parts, as there, it acts on the
    /// exercise's row (`AppSession.planned(by:)`), and a part with nothing left to do, whose sheet
    /// has its sets alone, has only the jump, where there is one. New section is in the sheet's
    /// menu alone.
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
            newSection: nil,
            swap: row.flatMap(exerciseSwap) == nil ? nil : {
                open(RowSheet(id: id, opensSwapping: true))
            },
            customize: row == nil ? nil : { open(RowSheet(id: id, opensCustomizing: true)) },
            remove: row.map { row in { delete(row) } },
        )
    }

    /// Moves a row dropped on the rail, in the rail's transaction, so the order changes as the
    /// card settles into its gap; it saves once, as any change does.
    func move(_ id: WorkoutExercise.ID, to slot: RailSlot<WorkoutExercise.ID>) {
        workout.move(id, to: WorkoutSlot(slot))
    }

    /// Moves a row one place with VoiceOver's Move up or Move down, and says which row it
    /// passed.
    func step(_ id: WorkoutExercise.ID, to slot: WorkoutSlot, wentUp: Bool) {
        closeHeartRate()
        withAnimation(.railChange) {
            _ = workout.move(id, to: slot)
        }
        if let announcement = workout.moveAnnouncement(for: id, wentUp: wentUp) {
            AccessibilityNotification.Announcement(announcement).post()
        }
    }
}
