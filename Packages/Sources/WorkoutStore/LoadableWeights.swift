/// Every weight some gear can make for an exercise, lightest first, and how to load each.
///
/// The weight is what the exercise's own is (`Load`): a bar's total, or one dumbbell's. Every end
/// in use carries the same plates, so a pair of handles needs four of a plate, and one handle, as
/// in a set done one side at a time, can take them all. Empty where nothing fits, as a pair does
/// with one of each kettlebell.
public struct LoadableWeights: Equatable, Sendable {
    /// One weight the gear makes.
    public struct Option: Equatable, Sendable {
        /// In the unit asked for, unrounded.
        public let weight: Weight
        /// The bar, handle, setting, or bell to use, as it was given.
        public let held: Weight
        /// The plates on each end, from the inside out: the biggest that fit first.
        public let eachEnd: [Weight]

        let mass: ExactMass

        /// How many pieces, held thing included, are marked in a unit other than its own.
        fileprivate var inOtherUnit: Int {
            ([held] + eachEnd).count { $0.unit != weight.unit }
        }
    }

    public let all: [Option]

    /// Two weights closer than this read alike to one decimal in kilograms.
    private static let readsAlike = ExactMass.gram * 50

    /// The weights `gear` makes for an exercise holding `load`, in `unit`, up to what a plan can
    /// hold.
    public init(_ gear: Gear, for load: Load, in unit: WeightUnit) {
        let ends = max(1, gear.ends)
        let limit = ExactMass(Weight(PlanLimits.weight.upperBound, unit)) ?? .gram
        let held = Stock.sorted(gear.held).filter { $0.count >= load.heldAtOnce }
        let plates = Stock.sorted(gear.plates)
            .filter { $0.mass >= .gram }
            .map { $0.shared(among: ends * load.heldAtOnce) }
        let stacks = Self.stacks(of: plates, upTo: limit, ends: ends)

        // Heaviest held first, so the first way to a weight is the one with the least to add.
        var byMass: [ExactMass: Option] = [:]
        for thing in held {
            for (onEnd, counts) in stacks {
                let mass = thing.mass + onEnd * ends
                guard mass <= limit, byMass[mass] == nil else { continue }
                byMass[mass] = Option(
                    weight: mass.weight(in: unit),
                    held: thing.weight,
                    eachEnd: zip(plates, counts).flatMap { plate, count in
                        Array(repeating: plate.weight, count: count)
                    },
                    mass: mass,
                )
            }
        }
        let options = byMass.values.sorted { $0.mass < $1.mass }
        let units = Set((held + plates).map(\.weight.unit))
        all = units.count > 1 ? Self.thinned(options) : options
    }

    /// The option that is `weight`, in either unit; nil where the gear can't make it.
    public func option(for weight: Weight) -> Option? {
        index(of: weight).map { all[$0] }
    }

    /// The next option up or down from `weight`, which need not be one itself; nil past the last.
    /// From one that isn't, it goes to the first that reads as another weight, so a step always
    /// shows.
    public func next(_ direction: StepDirection, from weight: Weight) -> Option? {
        if let index = index(of: weight) {
            let next = direction == .up ? index + 1 : index - 1
            return all.indices.contains(next) ? all[next] : nil
        }
        guard let mass = ExactMass(weight) else { return nil }
        return switch direction {
        case .up: all.first { $0.mass >= mass + Self.readsAlike }
        case .down: all.last { $0.mass + Self.readsAlike <= mass }
        }
    }

    /// The option closest to `weight`, the lighter of two as close; nil only with no options.
    public func nearest(to weight: Weight) -> Option? {
        guard let mass = ExactMass(weight) else { return nil }
        // `min` keeps the first of equals, and the options come lightest first.
        return all.min { $0.mass.distance(to: mass) < $1.mass.distance(to: mass) }
    }

    /// Within a gram, as two weights are the same mass anywhere (`Weight.sameMass`).
    private func index(of weight: Weight) -> Int? {
        guard let mass = ExactMass(weight) else { return nil }
        return all.firstIndex { $0.mass.distance(to: mass) <= .gram }
    }

    /// Each weight one end can carry, with how many of each of `plates` make it. `plates` come
    /// heaviest first, so of two ways to a weight, the one with more of the first plate they
    /// differ in is the one with the biggest plates.
    private static func stacks(
        of plates: [Stock],
        upTo limit: ExactMass,
        ends: Int,
    ) -> [ExactMass: [Int]] {
        var stacks = [ExactMass(hundredthsOfMicrograms: 0): [Int]()]
        for plate in plates {
            var taller: [ExactMass: [Int]] = [:]
            for (mass, counts) in stacks {
                for count in 0 ... plate.count {
                    let onEnd = mass + plate.mass * count
                    guard onEnd * ends <= limit else { break }
                    let ways = counts + [count]
                    if let other = taller[onEnd], !other.lexicographicallyPrecedes(ways) {
                        continue
                    }
                    taller[onEnd] = ways
                }
            }
            stacks = taller
        }
        return stacks
    }

    /// Pounds and kilograms together make weights a few grams apart. Of those that read alike,
    /// this keeps the one with the fewest pieces marked in the other unit, then the fewest
    /// plates, then the lighter.
    private static func thinned(_ options: [Option]) -> [Option] {
        let simplestFirst = options.sorted { one, other in
            (one.inOtherUnit, one.eachEnd.count, one.mass)
                < (other.inOtherUnit, other.eachEnd.count, other.mass)
        }
        var kept: [Option] = []
        for option in simplestFirst {
            let place = kept.partitioningIndex { $0.mass >= option.mass }
            let neighbors = kept[max(0, place - 1) ..< min(kept.count, place + 1)]
            if neighbors.allSatisfy({ $0.mass.distance(to: option.mass) >= readsAlike }) {
                kept.insert(option, at: place)
            }
        }
        return kept
    }
}

/// `Gear.Pieces` with their mass worked out.
private struct Stock {
    let weight: Weight
    let mass: ExactMass
    var count: Int

    /// Heaviest first, those of one mass counted together, and those that are no weight or none
    /// of left out.
    static func sorted(_ pieces: [Gear.Pieces]) -> [Self] {
        var byMass: [ExactMass: Self] = [:]
        for piece in pieces where piece.count >= 1 {
            guard let mass = ExactMass(piece.weight) else { continue }
            byMass[mass, default: Self(weight: piece.weight, mass: mass, count: 0)]
                .count += piece.count
        }
        return byMass.values.sorted { $0.mass > $1.mass }
    }

    func shared(among ends: Int) -> Self {
        Self(weight: weight, mass: mass, count: count / ends)
    }
}

extension Array {
    /// The first place where `isPast` holds, in an array where it never stops holding once it
    /// does.
    fileprivate func partitioningIndex(where isPast: (Element) -> Bool) -> Int {
        var low = 0, high = count
        while low < high {
            let middle = (low + high) / 2
            if isPast(self[middle]) {
                high = middle
            } else {
                low = middle + 1
            }
        }
        return low
    }
}
