import SwiftUI

/// Where a ruler's values sit along its content, `spacing` apart a tick: the scroll offset that
/// puts a value under the center line, and the tick a scroll offset rests on. The content leads
/// with half the ruler's width less half a tick, so offset 0 centers the first tick.
struct RulerScale: Equatable {
    let range: ClosedRange<Double>
    let tick: Double
    let spacing: CGFloat

    var count: Int {
        Int(((range.upperBound - range.lowerBound) / tick).rounded()) + 1
    }

    /// The offset that puts `value`, held to the range, under the line. A value off the ticks
    /// (a stored 27.3 lb) sits between its two, where it falls.
    func offset(of value: Double) -> CGFloat {
        let ticks = (value.clamped(to: range) - range.lowerBound) / tick
        return CGFloat(ticks) * spacing
    }

    /// The value of the tick nearest the line at offset `x`, held to the range.
    func value(at x: CGFloat) -> Double {
        // Held to 0 even when a bad tick leaves no ticks, where a range ending below 0 would trap.
        let index = Int((x / spacing).rounded()).clamped(to: 0 ... max(count - 1, 0))
        return mark(index)
    }

    /// The value of the tick at `index`, with none of a sum of tenths' floating point.
    func mark(_ index: Int) -> Double {
        ((range.lowerBound + Double(index) * tick) * 1000).rounded() / 1000
    }

    /// The scroll anchor that puts `value` under the line, whatever the ruler's width or
    /// spacing: content and ruler lead and trail by the same room, so the content's point at a
    /// fraction of its width lines up with the ruler's at that fraction when the offset is that
    /// fraction of the ticks' span.
    func anchor(of value: Double) -> UnitPoint {
        let span = CGFloat(count - 1) * spacing
        return UnitPoint(x: span > 0 ? offset(of: value) / span : 0, y: 0.5)
    }

    /// The offset of the tick where a ruler let go at `x`, moving at `velocity` points a second,
    /// comes to rest, held to the range.
    func landing(from x: CGFloat, velocity: CGFloat) -> CGFloat {
        snapped(x + RulerCoast.distance(from: velocity))
            .clamped(to: 0 ... offset(of: range.upperBound))
    }

    /// The offset of the tick nearest `x`, so a scroll comes to rest with a tick under the line.
    func snapped(_ x: CGFloat) -> CGFloat {
        (x / spacing).rounded() * spacing
    }
}
