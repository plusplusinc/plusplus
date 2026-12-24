import Foundation

/// An exercise's best round in one workout: the heaviest, and among those at that weight, the
/// most reps or the longest time. No weight orders as zero, so bodyweight to weighted is a gain.
public struct TopSet: Equatable, Sendable {
    public let numbers: SetNumbers

    public init(_ numbers: SetNumbers) {
        self.numbers = numbers
    }

    /// The weight in kilograms; zero for none.
    private var kilograms: Double {
        numbers.weight?.kilograms ?? 0
    }

    static func isBelow(_ one: Self, _ other: Self) -> Bool {
        let (oneWeight, otherWeight) = (one.kilograms, other.kilograms)
        if abs(oneWeight - otherWeight) > Weight.sameMass {
            return oneWeight < otherWeight
        }
        return one.numbers.target.amount < other.numbers.target.amount
    }

    /// How `self` compares with `earlier`, the same exercise's top set in a workout before;
    /// `.first` with none. Weight decides and the reps or time break a tie, so 8 × 135 lb to
    /// 5 × 150 lb is up 15 lb. One in reps against one in time, after a Customize, is `.changed`.
    public func change(from earlier: Self?) -> Change {
        guard let earlier else { return .first }
        let (now, then) = (numbers, earlier.numbers)
        guard then.target.isTime == now.target.isTime else { return .changed }
        let difference = kilograms - earlier.kilograms
        // In the later set's unit, or the earlier's when the later has none, to the decimals its
        // sets read to: one for a weight converted from the other unit.
        let unit = now.weight?.unit ?? then.weight?.unit ?? .pounds
        let isConverted = [now.weight, then.weight].contains { $0?.isConverted == true }
        let places = isConverted ? 10.0 : 100
        let gained = (Weight(abs(difference), .kilograms).shown(in: unit).amount * places)
            .rounded() / places
        // Two that read the same, 10 kg and 22 lb in pounds, are the same weight here.
        if gained > 0, abs(difference) > Weight.sameMass {
            let gain = Gain.weight(Weight(gained, unit))
            return difference > 0 ? .up(gain) : .down(gain)
        }
        let amount = now.target.amount - then.target.amount
        guard amount != 0 else { return .same }
        let gain: Gain = now.target.isTime
            ? .seconds(abs(amount))
            : .reps(abs(amount), withWeight: now.weight != nil)
        return amount > 0 ? .up(gain) : .down(gain)
    }
}

/// A top set against an earlier one.
public enum Change: Equatable, Sendable {
    /// No earlier one.
    case first
    case up(Gain)
    case same
    case down(Gain)
    /// One in reps and the other in time; shows nothing.
    case changed

    public var isUp: Bool {
        if case .up = self {
            true
        } else {
            false
        }
    }
}

/// How much a top set moved: a weight, reps, or seconds.
public enum Gain: Equatable, Sendable {
    case weight(Weight)
    /// `withWeight` when the set also carries a weight, so the figure says "reps" and can't be
    /// read as pounds.
    case reps(Int, withWeight: Bool)
    case seconds(Int)
}
