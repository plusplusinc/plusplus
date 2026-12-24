import CoreGraphics

/// Which row of a list is being read as it scrolls, and how far to scroll to show one. Every
/// place is in the content's own points, down from its top.
nonisolated enum ReadingLine {
    /// Where a list is scrolled, and how far it goes.
    struct Scroll: Equatable {
        var y: CGFloat
        var endY: CGFloat
        /// The area between the bars.
        var height: CGFloat
    }

    /// How far a list scrolls before a row is read, so a nudge doesn't light one.
    static let start: CGFloat = 8
    /// How far past a row's edge the line goes before the next is read, so one resting at an
    /// edge doesn't flicker between the two.
    static let hold: CGFloat = 6

    /// The row read at `scroll`; nil at rest at the top. The line goes with the scroll's
    /// progress, from the first row's top as it begins to the bottom of what shows as it ends,
    /// so it is always on the screen and every row has its turn, the first and the last too.
    /// `current` is the row read until now, which holds a little past its edges.
    static func row<ID: Hashable>(
        in rows: [(id: ID, place: ClosedRange<CGFloat>)],
        at scroll: Scroll,
        current: ID?,
    ) -> ID? {
        guard scroll.y > start, scroll.endY > start, let first = rows.first, let last = rows.last
        else { return nil }
        let progress = min((scroll.y - start) / (scroll.endY - start), 1)
        let end = scroll.endY + scroll.height
        let line = first.place.lowerBound + (end - first.place.lowerBound) * progress
        // The end is the last row's whatever is held.
        if progress < 1, let held = rows.first(where: { $0.id == current }),
           line >= held.place.lowerBound - hold, line <= held.place.upperBound + hold
        {
            return held.id
        }
        return (rows.last { $0.place.lowerBound <= line } ?? (progress < 1 ? first : last)).id
    }

    /// Where to scroll to show all of `place` under `covered`, the height of what is pinned at
    /// the top, and no farther; nil where it shows already. One too tall shows from its top.
    static func scroll(
        toShow place: ClosedRange<CGFloat>,
        from scroll: Scroll,
        covered: CGFloat,
    ) -> CGFloat? {
        let highest = place.lowerBound - covered
        let lowest = place.upperBound - scroll.height
        let y = min(max(min(max(scroll.y, lowest), highest), 0), scroll.endY)
        return abs(y - scroll.y) < 0.5 ? nil : y
    }
}
