import CoreGraphics

/// How tall a finished workout's list is, and where it scrolls to as one of its rows is opened
/// (`FinishedList`). Lengths are in points, and a scroll is from the list's top.
nonisolated struct FinishedPlaces: Equatable {
    struct Row: Equatable {
        /// Its height closed, and open.
        var closed: CGFloat = 0
        var open: CGFloat = 0
    }

    var rows: [Row] = []
    /// From under the bar to over the key.
    var visible: CGFloat = 0
    /// The workout's title, first in the list, and the chart under it.
    var header: CGFloat = 0
    var chart: CGFloat = 0
    /// The room under the last row.
    var end: CGFloat = 0

    /// The whole list with the row at `row` open.
    func height(opening row: Int?) -> CGFloat {
        header + chart + top(of: rows.count) + grown(row) + end
    }

    /// Where a list scrolled to `scrolled` goes as the row at `row` opens from a tap and the one
    /// at `open` closes. The tapped row stays where it is, unless that leaves some of it under the
    /// key; then it goes just far enough to show whole. The title and the chart never come back
    /// down for it: with any of them in sight they stay as they are, and the row moves up as the
    /// one over it closes.
    func scrolled(opening row: Int, closing open: Int?, from scrolled: CGFloat) -> CGFloat {
        let above = open.map { $0 < row ? grown($0) : 0 } ?? 0
        let top = header + chart + top(of: row)
        let whole = max(scrolled - above, top + rows[row].open - visible)
        let shown = max(min(whole, top), min(scrolled, header + chart))
        return min(shown, max(height(opening: row) - visible, header))
    }

    private func top(of row: Int) -> CGFloat {
        rows[..<row].reduce(0) { $0 + $1.closed }
    }

    private func grown(_ row: Int?) -> CGFloat {
        row.map { rows[$0].open - rows[$0].closed } ?? 0
    }
}
