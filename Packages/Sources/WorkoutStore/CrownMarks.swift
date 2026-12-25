import Foundation

/// The amounts a number stops at as the crown turns it, a detent each: close together where it is
/// small and a little matters, further apart as it grows, so a large one is not a long turn away.
/// A detent goes to the same amount however fast the turn, which moves faster by its detents
/// alone. The phone's − and + keep steps of their own (`WorkoutExercise.step(_:by:)`).
struct CrownMarks {
    /// `step` apart up to `end`, which is a mark of the band after it too.
    struct Band {
        let end: Double
        let step: Double
    }

    let bands: [Band]
    /// How far apart they are past the last band.
    let last: Double
    let range: ClosedRange<Double>
    /// The set's own number as planned, a mark wherever it falls, so a turn away from 53 lb can
    /// come back to it.
    let planned: Double

    private static let tolerance = 1e-9

    /// The next mark that way, or nil at the end of the range.
    func next(from amount: Double, _ direction: StepDirection) -> Double? {
        let mark: Double
        switch direction {
        case .up:
            guard amount < range.upperBound - Self.tolerance else { return nil }
            let band = bands.first { amount < $0.end - Self.tolerance }
            let next = amount.nextMark(of: band?.step ?? last, by: .up).toHundredths
            mark = min(next, band?.end ?? next)
        case .down:
            guard amount > range.lowerBound + Self.tolerance else { return nil }
            let step = bands.first { amount <= $0.end + Self.tolerance }?.step ?? last
            let below = bands.last { $0.end < amount - Self.tolerance }?.end ?? range.lowerBound
            mark = max(amount.nextMark(of: step, by: .down).toHundredths, below)
        }
        let passesPlanned = planned > min(amount, mark) + Self.tolerance
            && planned < max(amount, mark) - Self.tolerance
        return (passesPlanned ? planned : mark).clamped(to: range)
    }

    /// The marks from `amount` to each end of the range, down to up.
    func left(from amount: Double) -> ClosedRange<Int> {
        func count(_ direction: StepDirection) -> Int {
            sequence(first: amount) { next(from: $0, direction) }.dropFirst()
                .reduce(0) { count, _ in
                    count + 1
                }
        }
        return -count(.down) ... count(.up)
    }
}

extension Load {
    /// What its weights come in. Anything held, or a stack, goes up by 1 lb to 15, then 2.5 lb to
    /// 50; a bar, loaded a pair of plates at a time, by 5 lb from 15.
    fileprivate func crownBands(in unit: WeightUnit) -> [CrownMarks.Band] {
        switch (unit, self) {
        case (.pounds, .bar): [.init(end: 15, step: 1)]
        case (.pounds, .single), (.pounds, .pair), (.pounds, .stack): [
                .init(end: 15, step: 1),
                .init(end: 50, step: 2.5),
            ]
        case (.kilograms, .bar), (.kilograms, .stack): [.init(end: 10, step: 1)]
        case (.kilograms, .single), (.kilograms, .pair): [
                .init(end: 5, step: 0.5),
                .init(end: 20, step: 1),
            ]
        }
    }
}

extension DistanceUnit {
    /// A tenth of a mile or a kilometer to 5, then a half to 20; 50 m to 1,000, then 100 to 5,000.
    fileprivate var crownBands: [CrownMarks.Band] {
        switch self {
        case .miles, .kilometers: [.init(end: 5, step: step), .init(end: 20, step: 0.5)]
        case .meters: [.init(end: 1000, step: step), .init(end: 5000, step: 100)]
        }
    }

    fileprivate var crownLast: Double {
        switch self {
        case .miles, .kilometers: 1
        case .meters: 500
        }
    }
}

extension WorkoutExercise {
    /// Where the crown stops for `part`, of a set planned at `planned`; reps, and whatever else has
    /// no bands, a phone's step apart. Nil for the weight of an exercise without one.
    func crownMarks(of part: PlanPart, planned: Double) -> CrownMarks? {
        guard let (range, step) = steps(of: part) else { return nil }
        var (bands, last) = ([CrownMarks.Band](), step)
        if part == .weight, let load = exercise.load, let unit = shownWeight?.unit {
            bands = load.crownBands(in: unit)
        } else if part == .target, case let .distance(distance) = shownTarget {
            (bands, last) = (distance.unit.crownBands, distance.unit.crownLast)
        }
        return CrownMarks(bands: bands, last: last, range: range, planned: planned)
    }
}
