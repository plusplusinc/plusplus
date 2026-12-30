import DesignSystem
import SwiftUI
import WorkoutStore

extension RoutineScreen {
    /// A workout's row in one subroutine's card: the same workout can be in another's too.
    nonisolated struct RowID: Hashable {
        let workout: Workout.ID
        let subroutine: Subroutine.ID
    }

    /// Adds a workout from the sheet to the end of `subroutine`'s order, its row waiting unseen as
    /// the sheet starts down, then entering as soon as its place is in sight and uncovered.
    func add(_ id: Workout.ID, to subroutine: Subroutine.ID) {
        let added = ContinuousClock.now
        arrival.wait(for: RowID(workout: id, subroutine: subroutine))
        // The rows move where a third turns Shuffle back on, dealing them again.
        withAnimation(reduceMotion ? nil : .snappy) {
            session.addToRoutine(id, in: subroutine)
        }
        sheet = nil
        // The light impact at the tap, not as the row lands (Dave, 2026-12-03).
        landings += 1
        enterArriving(added: added, waitingFor: Self.sheetGone, landsWithImpact: false)
    }

    /// From a tap in Add workout to its sheet having left the screen, when an added row enters:
    /// measured on the simulator, 0.22 s from the medium height and 0.25 s from the full one.
    /// Let in sooner, as the sheet uncovered its place (0.15 s), the row read as coming too
    /// soon (2026-12-03).
    static let sheetGone: Duration = .milliseconds(250)

    /// Closes the sheet and pushes a new workout to be built, with the `name` typed in its search,
    /// if any; its row waits to enter until the pop brings Routine back (`onScreenArrival`).
    func create(named name: String, in subroutine: Subroutine.ID) {
        sheet = nil
        arrival.wait { [session] in
            await session.startNewInRoutine(named: name, in: subroutine)
            guard session.screen == .routineWorkout else { return nil }
            return RowID(workout: session.current.id, subroutine: subroutine)
        }
    }

    /// Lets the arriving row enter (`RowArrival`), plainly: as soon as its place, waiting unseen,
    /// is laid out, the page scrolls the least that brings the whole row's room there into sight,
    /// as far as the page reaches yet. Then, once the scroll has landed and what covered the place
    /// (`covered` after `added`) has gone, the place opens and the row fades in, in one move on
    /// `.scroll`, as slow as the page's own scroll (`.railChange` read too fast, 2026-12-03), the
    /// place held in sight as the page grows (`keepArrivalInView(on:)`), so the whole row ends in
    /// sight, and, with `landsWithImpact`, a light impact as it lands. One no longer in the order,
    /// a created workout left empty, has nothing to enter. With Reduce Motion the page jumps, the
    /// place is there at once, the card growing with it, and the row fades in (`ReorderStack`).
    func enterArriving(
        added: ContinuousClock.Instant,
        waitingFor covered: Duration,
        landsWithImpact: Bool = true,
    ) {
        arrival.enter(
            uncovered: added + covered,
            // With Reduce Motion the room is there at once, the card and what is below it with
            // it; only the row fades in (`ReorderStack`).
            on: reduceMotion ? nil : .scroll,
            for: .seconds(Motion.scroll),
            isListed: { [session] in
                session.routine[$0.subroutine]?.order.contains($0.workout) == true
            },
            scroll: scrollToArrival,
            landed: {
                if landsWithImpact {
                    landings += 1
                }
            },
        )
    }

    /// Adds a subroutine, with a light impact at the tap. Its card goes to its time's place among
    /// the others and enters as an added row does (`enterArriving(added:waitingFor:)`): the page
    /// scrolls to where it will be, then its room opens there as it fades in.
    func addSubroutine() {
        landings += 1
        let id = session.addSubroutine()
        cardArrival.wait(for: id)
        cardArrival.enter(
            uncovered: .now,
            on: reduceMotion ? nil : .scroll,
            for: .seconds(Motion.scroll),
            isListed: { [session] in session.routine[$0] != nil },
            scroll: scrollToArrival,
        )
    }

    /// Closes the subroutine's sheet, then, once it has left the screen, takes its card out: cut
    /// off from the bottom up as what is below rises over it (`CutAway`), or with Reduce Motion
    /// fading where it is. Not cancelled as the screen goes: Remove was confirmed.
    func removeSubroutine(_ id: Subroutine.ID) {
        let gone = ContinuousClock.now + Self.sheetGone
        sheet = nil
        Task {
            try? await beat(until: gone)
            withAnimation(reduceMotion ? .afterCardCrossfade : .snappy) {
                session.removeSubroutine(id)
            }
        }
    }

    /// The scroll before an entry, to the arriving row's or card's `place` on the page once it is
    /// laid out (`enterArriving(added:waitingFor:)`): the least that shows its room whole, as far
    /// as the page reaches now. Returns when it lands; nil when it has nowhere to go, or jumps.
    func scrollToArrival(_ place: ClosedRange<CGFloat>) -> ContinuousClock.Instant? {
        guard let pageExtent else { return nil }
        let wanted = pageExtent.scrolledY(showing: place)
        guard abs(wanted - pageExtent.scrolledY) > 1 else { return nil }
        withAnimation(reduceMotion ? nil : .scroll) { pagePosition.scrollTo(y: wanted) }
        return reduceMotion ? nil : .now + .seconds(Motion.scroll)
    }

    /// While an added row's or card's place opens, scrolls the page with it, a frame at a time,
    /// the least that keeps its room whole in sight as the page grows. It follows every change,
    /// not only growths, since a growth is reported before the scroll view has taken it (as the
    /// workout screen's `keepEndInView`).
    func keepArrivalInView(on extent: ScrollExtent) {
        guard let place = arrival.opening ?? cardArrival.opening else { return }
        let wanted = extent.scrolledY(showing: place)
        guard abs(wanted - extent.scrolledY) > 0.5 else { return }
        withTransaction(\.disablesAnimations, true) {
            pagePosition.scrollTo(y: wanted)
        }
    }

    /// The page's content, where an arriving row's place is measured for the page's scroll.
    /// Nonisolated, as it is read in a Sendable geometry closure.
    nonisolated static let pageSpace = "routine.page"
}

extension ScrollExtent {
    /// `scrolledY(showing:to:)` for a stretch.
    func scrolledY(showing stretch: ClosedRange<CGFloat>) -> CGFloat {
        scrolledY(showing: stretch.lowerBound, to: stretch.upperBound)
    }
}
