import Foundation

/// The wearer's heart rate as the Watch last read it through a workout, in beats a minute, and
/// when it was read.
public struct HeartRate: Equatable, Sendable {
    public var beatsPerMinute: Double
    public var at: Date

    public init(beatsPerMinute: Double, at: Date) {
        self.beatsPerMinute = beatsPerMinute
        self.at = at
    }

    /// How long a reading stays shown. Through a workout the Watch reads about every five
    /// seconds; a reading this old means it has stopped (the Watch off the wrist), and a number
    /// that old would read as the heart rate now.
    public static let shownFor: TimeInterval = 30

    /// The number as the pages show it, "124", while the reading is fresh at `now`; nil once it
    /// is older than `shownFor`.
    public func shown(at now: Date, locale: Locale = .current) -> String? {
        guard now.timeIntervalSince(at) <= Self.shownFor else { return nil }
        return Int(beatsPerMinute.rounded()).formatted(.number.locale(locale))
    }
}
