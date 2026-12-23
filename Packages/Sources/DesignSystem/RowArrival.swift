import SwiftUI

/// An added row's way into a `ReorderStack`, one named step at a time: it waits unseen, its place
/// is laid out and scrolled to, then the place opens as the row fades in. The beats run on one
/// held sequence, which a newer row or the screen's going cancels. Each waits on a deadline, never
/// an animation's completion, so no path leaves a row waiting. `Place` is where the row's room is,
/// as the screen measures it for its scrolls. A row onto a rail has `RailArrival`.
@Observable
public final class RowArrival<RowID: Hashable & Sendable, Place> {
    enum Step {
        /// In the stack, drawing nothing, with no beat playing: a created workout's row, until
        /// the screen is back from building it.
        case waiting(RowID)
        /// To be scrolled to as soon as its place is laid out.
        case placing(RowID)
        /// Scrolled to, the scroll landing at `lands`; nil when nothing had to move.
        case scrolling(RowID, lands: ContinuousClock.Instant?)
        /// Let go: its place opening as it fades in.
        case entering
    }

    /// The row that waits, which the stack draws nothing of (`ReorderStack`'s `arriving`). The
    /// only part observed, written only as it changes, so no other step redraws the screen.
    public private(set) var arriving: RowID?

    @ObservationIgnored private(set) var step: Step? {
        didSet {
            let waits: RowID? = switch step {
            case let .waiting(id), let .placing(id), let .scrolling(id, _): id
            case .entering, nil: nil
            }
            if waits != arriving {
                arriving = waits
            }
        }
    }

    /// Where the row's place is, from when it is first laid out until it has entered.
    @ObservationIgnored private var place: Place?
    @ObservationIgnored let sequence = SequenceTask()

    public init() { }

    /// The place opening now, for the screen to hold in sight as it grows; nil otherwise.
    public var opening: Place? {
        if case .entering = step { place } else { nil }
    }

    /// Row `id` takes its place unseen, until `enter`; a row before it, if one was still on its
    /// way, is let go at once.
    public func wait(for id: RowID) {
        stop()
        step = .waiting(id)
    }

    /// `wait(for:)`, for the row `make` adds, if it adds one. A newer row, or the screen going,
    /// only keeps that row from waiting: `make` isn't to stop when cancelled, or what it stores
    /// would be left half made.
    public func wait(forRowFrom make: @escaping @MainActor () async -> RowID?) {
        stop()
        sequence.run { [self] in
            let id = await make()
            try Task.checkCancellation()
            step = id.map { .waiting($0) }
        }
    }

    /// Lets the waiting row enter, if one is waiting: `scroll` runs as soon as its place is laid
    /// out (`measured(_:of:scroll:)`) and says when it lands, nil when nothing moves; then, once
    /// that has landed and `uncovered` has come, the row is let go on `animation`, and `landed`
    /// runs `length` later. One `isListed` no longer holds, as a created workout left empty, has
    /// nothing to enter.
    public func enter(
        uncovered: ContinuousClock.Instant,
        on animation: Animation?,
        for length: Duration,
        isListed: @escaping (RowID) -> Bool,
        scroll: (Place) -> ContinuousClock.Instant?,
        landed: @escaping () -> Void = { },
    ) {
        guard case let .waiting(id) = step else { return }
        guard isListed(id) else {
            stop()
            return
        }
        step = .placing(id)
        scrollIfDue(scroll)
        sequence.run { [self] in
            try await beat(until: uncovered)
            if case let .scrolling(_, lands?) = step {
                try await beat(until: lands)
            }
            guard isListed(id) else {
                stop()
                return
            }
            withAnimation(animation) { step = .entering }
            // Through the open, so the screen follows the place as it grows.
            try await beat(until: .now + length)
            stop()
            landed()
        }
    }

    /// Row `id`'s place, as it is laid out or moves, scrolled to by `scroll` if that is due.
    public func measured(
        _ place: Place,
        of id: RowID,
        scroll: (Place) -> ContinuousClock.Instant?,
    ) {
        guard id == arriving else { return }
        self.place = place
        scrollIfDue(scroll)
    }

    /// Ends the arrival where it is, the row let go with no motion: as the screen goes.
    public func stop() {
        sequence.cancel()
        step = nil
        place = nil
    }

    private func scrollIfDue(_ scroll: (Place) -> ContinuousClock.Instant?) {
        guard case let .placing(id) = step, let place else { return }
        step = .scrolling(id, lands: scroll(place))
    }
}
