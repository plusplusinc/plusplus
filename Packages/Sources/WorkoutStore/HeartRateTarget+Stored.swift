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

    /// Its zone as stored, 0 for off; nil for a range, which is stored as its low and high, and
    /// for one never set.
    var storedZone: Int? {
        switch self {
        case .off: 0
        case let .zone(number): number
        case .range, .neverSet: nil
        }
    }

    /// The range set by hand; nil for any other.
    var ownRange: HeartRateRange? {
        if case let .range(range) = self { range } else { nil }
    }
}
