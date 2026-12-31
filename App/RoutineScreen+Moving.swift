import DesignSystem
import Session
import SwiftUI
import WorkoutStore

extension RoutineScreen {
    /// The held row, as the card of `subroutine` shows it, for the page to draw on its card
    /// (`reorderDrag(_:among:card:entry:onCross:)`).
    func heldRow(_ id: Workout.ID, in subroutine: Subroutine.ID) -> some View {
        HeldRoutineRow(session: session, namer: namer, id: id, subroutine: subroutine)
    }

    /// What `subroutine`'s card does with a row held over it from another: none for a workout it
    /// has already, and, where Shuffle deals the place, one gap under its last row. Static, as
    /// `cross` is: the drag keeps what it is given, and the screen, which owns the drag, would
    /// never be let go.
    static func entry(
        of id: Workout.ID,
        into subroutine: Subroutine.ID,
        in session: AppSession,
    ) -> ReorderEntry {
        switch session.routine[subroutine]?.taking(id) {
        case .placed: .placed
        case .shuffled: .last
        case .refused, nil: .refused
        }
    }

    /// Moves a workout dropped in another card there, and gives that card's rows as they now
    /// show: as dropped, or as Shuffle deals them.
    static func cross(
        _ crossing: ReorderCrossing<Subroutine.ID, Workout.ID>,
        in session: AppSession,
    ) -> [Workout.ID] {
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

    /// VoiceOver's "Move to" another subroutine: `id` leaves `source`'s card as a removed row does
    /// and goes last in `target`'s order, or where Shuffle deals it, its row entering there as an
    /// added one does (`enterArriving`), the page scrolling to it. No haptic, as Move up has none.
    func move(_ id: Workout.ID, from source: Subroutine.ID, to target: Subroutine.ID) {
        // As the action read it: once moved, `target` has it and is no destination.
        let name = session.routine.spokenName(
            of: target,
            among: session.routine.destinations(for: id, from: source),
        )
        arrival.wait(for: RowID(workout: id, subroutine: target))
        withAnimation(reduceMotion ? nil : .snappy) {
            session.moveInRoutine(id, from: source, to: target)
        }
        enterArriving(added: .now, waitingFor: .zero, landsWithImpact: false)
        // The row VoiceOver was on is gone: what it reads next would cut this off.
        var moved = AttributedString("Moved to \(name)")
        moved.accessibilitySpeechAnnouncementPriority = .high
        AccessibilityNotification.Announcement(moved).post()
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
