import DesignSystem
import Session
import SwiftUI
import WorkoutStore

extension RoutineScreen {
    /// The held row, as the card of `subroutine` shows it, for the page to draw on its card
    /// (`reorderDrag(_:card:entry:onCross:)`).
    func heldRow(_ id: Workout.ID, in subroutine: Subroutine.ID) -> some View {
        HeldRoutineRow(session: session, namer: namer, id: id, subroutine: subroutine)
    }

    /// What `subroutine`'s card does with a row held over it from another: none for a workout it
    /// has already, and, where Shuffle deals the place, one gap under its last row.
    func entry(of id: Workout.ID, into subroutine: Subroutine.ID) -> ReorderEntry {
        switch session.routine[subroutine]?.taking(id) {
        case .placed: .placed
        case .shuffled: .last
        case .refused, nil: .refused
        }
    }

    /// Moves a workout dropped in another card there, and gives that card's rows as they now
    /// show: as dropped, or as Shuffle deals them.
    func cross(_ crossing: ReorderCrossing<Subroutine.ID, Workout.ID>) -> [Workout.ID] {
        session.moveInRoutine(
            crossing.row,
            from: crossing.from,
            to: crossing.to,
            droppedAs: crossing.rows,
        )
        guard let target = session.routine[crossing.to] else { return [] }
        let saved = Set(session.listed.map(\.id))
        return session.outlook(of: target).rows.filter(saved.contains)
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
