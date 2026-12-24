import Foundation

/// How far up and down a heart rate is drawn, and the round heart rates lined across it, so its
/// height can be read.
///
/// It covers the heart rate drawn, and at least `least` beats, with that centered: a steady heart
/// rate looks steady, not like a mountain range.
struct HeartRateScale: Equatable {
    /// Beats a minute, from the lowest drawn to the highest.
    let range: ClosedRange<Double>
    /// The round heart rates in it, two or three, lowest first.
    let lines: [Int]

    private static let least = 40.0
    private static let mostLines = 3
    /// The last is for a range no heart rate goes through, past 150 beats; the smallest that
    /// leaves no more than `mostLines` always leaves two.
    private static let steps = [10, 20, 30, 40, 50, 100]

    init(_ drawn: ClosedRange<Double>) {
        let spare = max(Self.least - (drawn.upperBound - drawn.lowerBound), 0) / 2
        let range = drawn.lowerBound - spare ... drawn.upperBound + spare
        self.range = range
        lines = Self.steps.lazy.map { step in
            let first = Int((range.lowerBound / Double(step)).rounded(.up)) * step
            return Array(stride(from: first, through: Int(range.upperBound), by: step))
        }
        .first { $0.count <= Self.mostLines } ?? []
    }

    /// How far up it `beats` is, from 0 to 1.
    func level(_ beats: Double) -> Double {
        (beats - range.lowerBound) / (range.upperBound - range.lowerBound)
    }
}
