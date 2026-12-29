import Foundation

/// The part of a chart that is drawn, zoomed in by a pinch: from 0, its start, to 1, its end. Past
/// either while a pinch pulls it there, as a scroll view goes past its content.
nonisolated struct ChartWindow: Equatable {
    var lower: Double
    var upper: Double

    static let whole = Self(0 ... 1)

    init(_ range: ClosedRange<Double>) {
        lower = range.lowerBound
        upper = range.upperBound
    }

    private init(lower: Double, width: Double) {
        self.lower = lower
        upper = lower + width
    }

    var width: Double { upper - lower }

    /// What is `share` of the way across it.
    func place(across share: Double) -> Double {
        lower + share * width
    }

    /// How far across it `place` is.
    func share(of place: Double) -> Double {
        (place - lower) / max(width, .leastNonzeroMagnitude)
    }

    /// It under two fingers `scale` times as far apart as they were on it, what they had between
    /// them still there, `share` across: no narrower than `least` nor wider than all of the chart
    /// but by a little, the less the further they go.
    func pinched(
        by scale: Double,
        across share: Double,
        from start: Double,
        least: Double,
    ) -> Self {
        let place = place(across: start)
        let asked = width / max(scale, .leastNonzeroMagnitude)
        let width = if asked > 1 {
            1 + Self.pulled(asked - 1)
        } else if asked < least {
            // As far past the least as the same pinch past the most.
            least / (1 + Self.pulled(least / asked - 1))
        } else {
            asked
        }
        let lower = place - share * width
        // All of it is in its middle; any less stops at the ends, with the same give.
        guard width < 1 else { return Self(lower: (1 - width) / 2, width: width) }
        let end = 1 - width
        if lower < 0 {
            return Self(lower: -width * Self.pulled(-lower / width), width: width)
        }
        if lower > end {
            return Self(lower: end + width * Self.pulled((lower - end) / width), width: width)
        }
        return Self(lower: lower, width: width)
    }

    /// Where it goes once let go: within the chart, and all of it if it nearly was.
    func settled(least: Double) -> Self {
        guard width < Self.nearlyWhole else { return .whole }
        let width = max(width, least)
        let lower = lower + (self.width - width) / 2
        return Self(lower: min(max(lower, 0), 1 - width), width: width)
    }

    /// It moved along the chart by `share` of its own width, as far as the chart goes.
    func moved(by share: Double) -> Self {
        Self(lower: min(max(lower + share * width, 0), max(1 - width, 0)), width: width)
    }

    /// How far something pulled `distance` past its end goes, never more than `give`.
    private static func pulled(_ distance: Double) -> Double {
        give * (1 - 1 / (distance / give + 1))
    }

    private static let give = 0.15
    private static let nearlyWhole = 0.95
}
