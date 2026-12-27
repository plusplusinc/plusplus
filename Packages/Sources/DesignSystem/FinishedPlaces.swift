import CoreGraphics

/// Where a finished workout's list and its chart are drawn, however far it has been scrolled
/// (`FinishedList`).
///
/// Each exercise that opens takes `step` of scrolling, and the list moves only as far as it has
/// to: from its top at the first to its end at the last, the open row always whole between the
/// chart and the key. Rows are counted from the list's top, and lengths are in points.
nonisolated struct FinishedPlaces: Equatable {
    struct Row: Equatable {
        /// Its height closed, and open.
        var closed: CGFloat = 0
        var open: CGFloat = 0
        /// Whether it opens: one with nothing done doesn't.
        var opens = true
    }

    var rows: [Row] = []
    /// From under the chart to over the key.
    var room: CGFloat = 0
    /// What scrolls away over the chart: the workout's title.
    var header: CGFloat = 0

    /// How far a scroll goes from one exercise to the next.
    static let step: CGFloat = 84
    /// How much of a step past the open one the next opens: past half, so a finger resting
    /// between two doesn't go back and forth.
    static let reach: CGFloat = 0.6

    /// The rows that open, by their places in `rows`.
    var opening: [Int] {
        rows.indices.filter { rows[$0].opens }
    }

    /// How far it scrolls past the header: a step for each exercise after the first, and never
    /// less than what doesn't fit, so the list never runs ahead of the finger.
    var length: CGFloat {
        let steps = CGFloat(max(opening.count - 1, 0)) * Self.step
        return max(steps, opening.map { over(opening: $0) }.max() ?? over(opening: nil))
    }

    /// Whether every row fits, open, between the chart and the key.
    var fits: Bool {
        rows.allSatisfy { !$0.opens || $0.open <= room }
    }

    /// The row to have open once scrolled to `scrolled`, with the one at `row` open.
    func opened(at scrolled: CGFloat, from row: Int?) -> Int? {
        let opening = opening
        guard opening.count > 1, let row, let place = opening.firstIndex(of: row) else {
            return row ?? opening.first
        }
        let along = share(at: scrolled) * CGFloat(opening.count - 1)
        guard abs(along - CGFloat(place)) > Self.reach else { return row }
        return opening[Int(along.rounded())]
    }

    /// Where the list is scrolled to once the row at `row` has been opened from a tap: the first
    /// leaves the title where it is, if it shows.
    func scrolled(opening row: Int, from scrolled: CGFloat) -> CGFloat {
        let opening = opening
        guard let place = opening.firstIndex(of: row) else { return scrolled }
        guard place > 0 else { return min(scrolled, header) }
        return header + length * CGFloat(place) / CGFloat(opening.count - 1)
    }

    /// How far above the chart's foot the list's top is, once scrolled to `scrolled` with the row
    /// at `row` open: never more than its open row leaves, nor less than it needs.
    func lift(opening row: Int?, at scrolled: CGFloat) -> CGFloat {
        let lift = share(at: scrolled) * over(opening: row)
        guard let row, rows.indices.contains(row) else { return lift }
        let top = rows[..<row].reduce(0) { $0 + $1.closed }
        return min(max(lift, top + rows[row].open - room), top)
    }

    /// How far through its scrolling it is, from 0 to 1.
    private func share(at scrolled: CGFloat) -> CGFloat {
        let length = length
        return length > 0 ? min(max((scrolled - header) / length, 0), 1) : 0
    }

    /// How much of the list doesn't fit with the row at `row` open.
    private func over(opening row: Int?) -> CGFloat {
        let closed = rows.reduce(0) { $0 + $1.closed }
        let grown = row.map { rows[$0].open - rows[$0].closed } ?? 0
        return max(closed + grown - room, 0)
    }
}
