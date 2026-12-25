import Foundation

/// The heart rate a ride is held to: none, one of the person's zones in Apple Health, or a range
/// of their own.
public enum HeartRateTarget: Equatable, Sendable {
    /// Not chosen, so held to `standard`, and stored as nothing, so that can change.
    case neverSet
    case off
    /// By its number as people say it, the easiest 1.
    case zone(Int)
    case range(HeartRateRange)

    /// What a ride that never set one is held to.
    static let standard = Self.zone(2)

    /// What it holds the ride to: itself, or `standard` for one never set.
    public var held: Self {
        self == .neverSet ? .standard : self
    }

    /// The beats a minute it means with `zones`, the person's, the easiest first; nil when off, or
    /// for a zone they don't have.
    public func range(in zones: [HeartRateRange]) -> HeartRateRange? {
        switch held {
        case .off, .neverSet: nil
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

    /// "121–138"; "≤ 119" or "≥ 161" with one end.
    public func text(locale: Locale = .current) -> String {
        switch (low?.localized(locale), high?.localized(locale)) {
        case let (low?, high?): "\(low)–\(high)"
        case let (nil, high?): "≤ \(high)"
        case let (low?, nil): "≥ \(low)"
        case (nil, nil): ""
        }
    }

    /// "121 to 138", for VoiceOver.
    public func spoken(locale: Locale = .current) -> String {
        switch (low?.localized(locale), high?.localized(locale)) {
        case let (low?, high?): String(localized: "\(low) to \(high)")
        case let (nil, high?): String(localized: "\(high) or less")
        case let (low?, nil): String(localized: "\(low) or more")
        case (nil, nil): ""
        }
    }

    /// The lows and highs a range set by hand can have, a low always under some high.
    public static let lows = Array(PlanLimits.heartRate.dropLast())
    public static let highs = Array(PlanLimits.heartRate.dropFirst())

    /// Both ends for a pair of wheels: an open one at the wheel's own end.
    public var wheels: (low: Int, high: Int) {
        (low ?? PlanLimits.heartRate.lowerBound, high ?? PlanLimits.heartRate.upperBound)
    }

    /// With `low` turned, its high pushed up to stay above it.
    public func turning(low: Int) -> Self {
        Self(low: low, high: max(wheels.high, low + 1))
    }

    /// With `high` turned, its low pushed down to stay below it.
    public func turning(high: Int) -> Self {
        Self(low: min(wheels.low, high - 1), high: high)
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
