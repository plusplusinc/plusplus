import CoreGraphics

/// A heart rate's every reading, drawn as finely as there is room for. Close up it is the readings
/// themselves; further out each is the mean of those around it, over more of them the further out,
/// so the line never becomes noise. It gets there by degrees: zoomed, its shape changes as smoothly
/// as its width. Whatever the zoom it goes through `peaks`, so it reaches the heart rates lined
/// across it.
nonisolated struct HeartRateDetail {
    fileprivate struct Run {
        let points: [CGPoint]
        /// The area under the line from its start to each point.
        let areas: [Double]
        /// Which of its points are peaks.
        let peaks: [Int]
    }

    private let runs: [Run]
    private let levels: ClosedRange<Double>

    /// `peaks` are where across, from 0 to 1, some of the points of `runs` are.
    init(_ runs: [[CGPoint]], through peaks: [Double]) {
        let peaks = Set(peaks)
        self.runs = runs.map { points in
            var area = 0.0
            let areas = points.indices.map { index in
                if index > 0 {
                    let (last, point) = (points[index - 1], points[index])
                    area += (point.x - last.x) * (point.y + last.y) / 2
                }
                return area
            }
            return Run(
                points: points,
                areas: areas,
                peaks: points.indices.filter { peaks.contains(points[$0].x) },
            )
        }
        let levels = runs.joined().map { Double($0.y) }
        self.levels = (levels.min() ?? 0) ... (levels.max() ?? 1)
    }

    /// How much of what is drawn each point is the mean of.
    private static let share = 1.0 / 120

    /// The line in `window` and to the next reading on each side, across from 0 to 1 of that.
    func drawn(in window: ChartWindow) -> [[CGPoint]] {
        let width = window.width * Self.share
        return runs.compactMap { run -> [CGPoint]? in
            let first = run.points.firstIndex { $0.x >= window.lower } ?? run.points.endIndex
            let end = run.points.lastIndex { $0.x <= window.upper } ?? -1
            let shown = max(first - 1, 0) ... min(max(end + 1, 0), max(run.points.count - 1, 0))
            guard run.points.count > 1, first <= end + 1, first < run.points.count, end >= 0
            else { return nil }
            let peaks = run.peaks.map { index in
                let point = run.points[index]
                return (x: Double(point.x), lift: point.y - run.mean(around: point.x, over: width))
            }
            return run.points[shown].map { point in
                let lift = peaks.reduce(0) { lift, peak in
                    lift + peak.lift * max(1 - abs(point.x - peak.x) / width, 0)
                }
                let level = run.mean(around: point.x, over: width) + lift
                return CGPoint(
                    x: window.share(of: point.x),
                    y: min(max(level, levels.lowerBound), levels.upperBound),
                )
            }
        }
    }
}

extension HeartRateDetail.Run {
    /// The line's mean over `width` around `x`, as much of that as it has.
    fileprivate nonisolated func mean(around x: Double, over width: Double) -> Double {
        let start = max(x - width / 2, points[0].x)
        let end = min(x + width / 2, points[points.count - 1].x)
        guard end > start else { return points[0].y }
        return (area(to: end) - area(to: start)) / (end - start)
    }

    /// The area under the line up to `x`.
    private nonisolated func area(to x: Double) -> Double {
        // The last point no further than `x`.
        var (low, high) = (0, points.count - 1)
        while low < high {
            let middle = (low + high + 1) / 2
            if points[middle].x <= x {
                low = middle
            } else {
                high = middle - 1
            }
        }
        guard low + 1 < points.count else { return areas[low] }
        let (point, next) = (points[low], points[low + 1])
        let across = x - point.x
        let slope = (next.y - point.y) / max(next.x - point.x, .leastNonzeroMagnitude)
        return areas[low] + across * (point.y + slope * across / 2)
    }
}
