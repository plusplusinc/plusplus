/// The heart rate a ride is held to: none, one of the person's zones in Apple Health, or a range
/// of their own.
public enum HeartRateTarget: Equatable, Sendable {
    case off
    /// By its number as people say it, the easiest 1.
    case zone(Int)
    case range(HeartRateRange)

    /// What a ride that never set one reads as.
    static let neverSet = Self.zone(2)

    /// The beats a minute it means with `zones`, the person's, the easiest first; nil when off, or
    /// for a zone they don't have.
    public func range(in zones: [HeartRateRange]) -> HeartRateRange? {
        switch self {
        case .off: nil
        case let .zone(number): zones.indices.contains(number - 1) ? zones[number - 1] : nil
        case let .range(range): range
        }
    }
}

/// Whole beats a minute, both ends in it. The easiest zone may have no low, and the hardest no
/// high.
public struct HeartRateRange: Equatable, Sendable {
    public var low: Int?
    public var high: Int?

    public init(low: Int?, high: Int?) {
        self.low = low
        self.high = high
    }
}

extension HeartRateTarget {
    /// A stored target, its zone 0 for off; nil for none, or one this build can't read.
    init?(storedZone zone: Int?, low: Int?, high: Int?) {
        if let zone {
            guard zone == 0 || PlanLimits.heartRateZones.contains(zone) else { return nil }
            self = zone == 0 ? .off : .zone(zone)
        } else if let low, let high, low < high, PlanLimits.heartRate.contains(low),
                  PlanLimits.heartRate.contains(high)
        {
            self = .range(HeartRateRange(low: low, high: high))
        } else {
            return nil
        }
    }

    /// Its zone as stored, 0 for off; nil for a range, which is stored as its low and high.
    var storedZone: Int? {
        switch self {
        case .off: 0
        case let .zone(number): number
        case .range: nil
        }
    }

    /// The range set by hand; nil for off or a zone.
    var ownRange: HeartRateRange? {
        if case let .range(range) = self { range } else { nil }
    }
}
