import DesignSystem
import Session
import SwiftUI
import WorkoutStore

extension RoutineScreen {
    /// The held row, as the card of `subroutine` shows it, for the page to draw on its card
    /// (`reorderDrag(_:card:)`).
    func heldRow(_ id: Workout.ID, in subroutine: Subroutine.ID) -> some View {
        HeldRoutineRow(session: session, namer: namer, id: id, subroutine: subroutine)
    }
}

/// `RoutineScreen`'s held row. Its own view, so what it reads of the routine redraws only it.
private struct HeldRoutineRow: View {
    let session: AppSession
    let namer: WorkoutNamer
    let id: Workout.ID
    let subroutine: Subroutine.ID

    var body: some View {
        if let subroutine = session.routine[subroutine],
           let workout = session.listed.first(where: { $0.id == id })
        {
            let outlook = session.outlook(of: subroutine)
            let isMovable = subroutine.inEffect == .loop
            RoutineRow(
                workout: workout,
                name: namer.listedName(of: workout),
                place: isMovable ? outlook.rows.firstIndex(of: id).map { $0 + 1 } : nil,
                next: WorkoutNext(
                    outlook,
                    of: subroutine,
                    now: session.now(),
                    calendar: .current,
                ),
            )
        }
    }
}
