/// A finger on a `RangeSlider`, in the scale's own numbers: which end it has, where the two ends
/// are drawn while it is down, and the range they read.
///
/// It has the end nearest where it came down. Where both ends are on one number, it has the end on
/// the side it came down, or down on the two of them, on the side it moves to. Down on an end it
/// moves that end by as much as it moves; down on the bare track it brings the end to it. The end
/// it has follows it between the numbers, and carries the other along past it; back the other way
/// in the same drag, the other is left where it was.
nonisolated struct RangeDrag: Equatable {
    let scale: ClosedRange<Int>
    /// The range as the finger came down.
    let start: ClosedRange<Int>
    /// Where the finger came down, and where it is.
    let touched: Double
    var current: Double
    /// How far from an end's middle a touch is still on it.
    let grip: Double

    /// Where each end is drawn, the lower never past the upper.
    var ends: ClosedRange<Double> {
        let (lower, upper) = (Double(start.lowerBound), Double(start.upperBound))
        let hasUpper = if lower < upper {
            abs(touched - upper) < abs(touched - lower)
        } else if abs(touched - upper) <= grip {
            current > touched
        } else {
            touched > upper
        }
        let end = hasUpper ? upper : lower
        let moved = abs(touched - end) <= grip ? end + current - touched : current
        let place = moved.clamped(to: Double(scale.lowerBound) ... Double(scale.upperBound))
        return hasUpper ? min(lower, place) ... place : place ... max(upper, place)
    }

    /// The range read, each end on its nearest number.
    var range: ClosedRange<Int> {
        let ends = ends
        return Int(ends.lowerBound.rounded()) ... Int(ends.upperBound.rounded())
    }
}
