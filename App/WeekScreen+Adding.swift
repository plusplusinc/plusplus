import DesignSystem
import SwiftUI
import WorkoutStore

extension WeekScreen {
    /// Adds a workout from the sheet to the order's end, its row waiting unseen as the sheet
    /// starts down, then entering as soon as its place is in sight and uncovered.
    func add(_ id: Workout.ID) {
        let added = ContinuousClock.now
        arriving = id
        session.addToWeek(id)
        isAdding = false
        // The light impact at the tap, not as the row lands (Dave, 2026-12-03).
        landings += 1
        enterArriving(added: added, waitingFor: Self.sheetGone, landsWithImpact: false)
    }

    /// From a tap in Add workout to its sheet having left the screen, when an added row enters:
    /// measured on the simulator, 0.22 s from the medium height and 0.25 s from the full one.
    /// Let in sooner, as the sheet uncovered its place (0.15 s), the row read as coming too
    /// soon (2026-12-03).
    static let sheetGone: Duration = .milliseconds(250)

    /// Closes the sheet and pushes a new workout to be built; its row waits to enter until the
    /// pop brings Routine back (`onScreenArrival`).
    func create() {
        isAdding = false
        Task {
            await session.startNewInWeek()
            if session.screen == .weekWorkout {
                arriving = session.opened.id
            }
        }
    }

    /// Lets the arriving row enter, plainly: as soon as its place, waiting unseen, is laid out,
    /// the list scrolls the least that brings the whole row's room there into sight, as far as
    /// the list reaches yet, and the page where it scrolls, which shows above a medium sheet as
    /// it goes; at the order's end, as with Loop, that is the list's end. Then, once the scroll
    /// has landed and what covered the place (`covered` after `added`) has gone, the place opens
    /// and the row fades in, in one move on `.scroll`, as slow as the list's own scroll
    /// (`.railChange` read too fast, 2026-12-03), the place held in sight as the list
    /// grows (`keepArrivalInView(on:in:with:)`), so the whole row ends in sight, and, with
    /// `landsWithImpact`, a light impact as it lands. Each beat waits on a deadline, never an
    /// animation's completion, so no
    /// path leaves a row waiting. One no longer in the order, a created workout left empty, has
    /// nothing to enter. With Reduce Motion the list jumps, the place is there at once, nothing
    /// below it sliding, the card growing at once too, and the row fades in (`ReorderStack`).
    func enterArriving(
        added: ContinuousClock.Instant,
        waitingFor covered: Duration,
        landsWithImpact: Bool = true,
    ) {
        guard let id = arriving else { return }
        guard session.weekPlan.order.contains(id) else {
            arriving = nil
            return
        }
        arrivalScrollLands = nil
        isArrivalScrollDue = true
        scrollToArrivalIfDue()
        Task {
            try? await Task.sleep(until: added + covered, tolerance: .zero, clock: .continuous)
            if let lands = arrivalScrollLands {
                try? await Task.sleep(until: lands, tolerance: .zero, clock: .continuous)
            }
            isArrivalScrollDue = false
            guard arriving == id else { return }
            isEntering = true
            defer {
                isEntering = false
                arrivalPlace = nil
            }
            // With Reduce Motion the room is there at once, the card and what is below it with
            // it; only the row fades in (`ReorderStack`).
            withAnimation(reduceMotion ? nil : .scroll) { arriving = nil }
            // Through the open, so the list follows the place as it grows.
            try? await Task.sleep(for: .seconds(Motion.scroll), tolerance: .zero)
            if landsWithImpact {
                landings += 1
            }
        }
    }

    /// The scroll before an entry, once the arriving row's place is laid out
    /// (`enterArriving(added:waitingFor:)`): the list and the page each the least that shows the
    /// row's room whole, as far as each reaches now.
    func scrollToArrivalIfDue() {
        guard isArrivalScrollDue, let place = arrivalPlace, place.id == arriving else { return }
        isArrivalScrollDue = false
        let list = listExtent.map { ($0, $0.scrolledY(showing: place.inList)) }
        let page = pageExtent.map { ($0, $0.scrolledY(showing: place.onPage)) }
        let moves = [list, page].contains { $0.map { abs($1 - $0.scrolledY) > 1 } ?? false }
        guard moves else { return }
        withAnimation(reduceMotion ? nil : .scroll) {
            list.map { scrollPosition.scrollTo(y: $1) }
            page.map { pagePosition.scrollTo(y: $1) }
        }
        if !reduceMotion {
            arrivalScrollLands = .now + .seconds(Motion.scroll)
        }
    }

    /// While an added row's place opens, scrolls `position` with it, a frame at a time, the
    /// least that keeps the row's room whole in sight as the content grows, and as the card
    /// grows to its cap and the rows begin to overflow it. It follows every change, not only
    /// growths, since a growth is reported before the scroll view has taken it (as the workout
    /// screen's `keepEndInView`). At the order's end this holds the list's end in sight.
    func keepArrivalInView(
        on extent: ScrollExtent,
        in space: KeyPath<ArrivalPlace, ClosedRange<CGFloat>>,
        with position: Binding<ScrollPosition>,
    ) {
        guard isEntering, let place = arrivalPlace else { return }
        let wanted = extent.scrolledY(showing: place[keyPath: space])
        guard abs(wanted - extent.scrolledY) > 0.5 else { return }
        withTransaction(\.disablesAnimations, true) {
            position.wrappedValue.scrollTo(y: wanted)
        }
    }

    /// The list's content, where a row's place is measured for the list's scroll.
    /// Nonisolated, as both are read in `ArrivalPlace`, from a Sendable geometry closure.
    nonisolated static let listSpace = "week.list"
    /// The page's content, where it is measured for the page's scroll.
    nonisolated static let pageSpace = "week.page"
}

/// Where the arriving row's place is: the room the whole row takes once it has entered, from its
/// top, in the list's content and in the page's.
nonisolated struct ArrivalPlace: Equatable, Sendable {
    let id: Workout.ID
    let inList: ClosedRange<CGFloat>
    let onPage: ClosedRange<CGFloat>

    /// The place of row `id`, as `proxy` lays it out.
    init(of id: Workout.ID, _ proxy: GeometryProxy) {
        self.id = id
        let list = proxy.frame(in: .named(WeekScreen.listSpace))
        let page = proxy.frame(in: .named(WeekScreen.pageSpace))
        inList = list.minY ... list.maxY
        onPage = page.minY ... page.maxY
    }
}

extension ScrollExtent {
    /// `scrolledY(showing:to:)` for a stretch.
    func scrolledY(showing stretch: ClosedRange<CGFloat>) -> CGFloat {
        scrolledY(showing: stretch.lowerBound, to: stretch.upperBound)
    }
}
