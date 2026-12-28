import CoreGraphics

/// How tall a finished workout's list is, and where it scrolls to as one of its rows is opened
/// (`FinishedList`). Lengths are in points, and a scroll is from the list's top.
nonisolated struct FinishedPlaces: Equatable {
    struct Row: Equatable {
        /// Its height closed, and open.
        var closed: CGFloat = 0
        var open: CGFloat = 0
        /// Whether it opens: one with nothing done doesn't.
        var opens = true
    }

    var rows: [Row] = []
    /// From under the bar to over the key.
    var visible: CGFloat = 0
    /// The workout's title, first in the list, and the chart under it.
    var header: CGFloat = 0
    var chart: CGFloat = 0
    /// The room under the last row, and under an open one brought up from under the key.
    var end: CGFloat = 0

    /// Whether every row fits, open, between the chart and the key.
    var fits: Bool {
        rows.allSatisfy { !$0.opens || $0.open <= visible - chart - end }
    }

    /// The whole list with the row at `row` open.
    func height(opening row: Int?) -> CGFloat {
        header + chart + top(of: rows.count) + grown(row) + end
    }

    /// Where a list scrolled to `scrolled` goes as the row at `row` opens from a tap and the one
    /// at `open` closes. The tapped row stays where it is, unless that leaves some of it under the
    /// key or the chart, kept under the bar where it `isPinned`; then it goes just far enough to
    /// show whole. It never comes back to a title already gone: near the top, where there is no
    /// more to scroll back, the row moves up as the one over it closes. Nor, where there is the
    /// room, does it stop with a title in sight mostly gone, or having moved the row, with one
    /// over it cut through: that goes the rest of the way.
    func scrolled(
        opening row: Int,
        closing open: Int?,
        from scrolled: CGFloat,
        isPinned: Bool,
    ) -> CGFloat {
        let above = open.map { $0 < row ? grown($0) : 0 } ?? 0
        let top = header + chart + top(of: row)
        let whole = max(scrolled - above, top + rows[row].open + end - visible)
        let shown = min(whole, top - (isPinned ? chart : 0))
        let most = max(height(opening: row) - visible, header)
        let end = min(max(shown, min(scrolled, header)), most)
        let takesTitle = scrolled < end && end > header / 2 && end < header
            && height(opening: row) - visible >= header
        guard !takesTitle else { return header }
        guard end > scrolled - above, let past = pastCut(at: end, isPinned: isPinned), past <= most
        else { return end }
        return past
    }

    /// Where the closed row that the bar, or a chart kept under it, cuts through at `scrolled` is
    /// just gone; nil with none cut.
    private func pastCut(at scrolled: CGFloat, isPinned: Bool) -> CGFloat? {
        let start = header + (isPinned ? 0 : chart)
        return rows.indices.first { index in
            let over = scrolled - start - top(of: index)
            return over > Spacing.xs && over < rows[index].closed
        }
        .map { start + top(of: $0 + 1) }
    }

    private func top(of row: Int) -> CGFloat {
        rows[..<row].reduce(0) { $0 + $1.closed }
    }

    private func grown(_ row: Int?) -> CGFloat {
        row.map { rows[$0].open - rows[$0].closed } ?? 0
    }
}
