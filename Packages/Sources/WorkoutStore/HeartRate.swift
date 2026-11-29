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

    /// How long the pages wait for a workout's first reading, the Watch's sensor starting, before
    /// they show none.
    public static let waitsFor: TimeInterval = 15

    /// What the pages show of the heart rate.
    public enum Shown: Equatable, Sendable {
        /// A fresh reading's number, "124".
        case reading(String)
        /// No reading yet in a workout started under `waitsFor` ago.
        case waiting
        /// No fresh reading: none after the wait, one gone stale, or reading denied, which
        /// comes as none.
        case noReading
    }

    /// What the pages show at `now` for the latest `reading` in a workout started at `start`: its
    /// number while fresh; waiting while the workout has had none and started under `waitsFor`
    /// ago; else none. A reading gone stale later goes straight to none.
    public static func shown(
        _ reading: Self?,
        startedAt start: Date,
        at now: Date,
        locale: Locale = .current,
    ) -> Shown {
        if let reading, reading.at >= start {
            return reading.shown(at: now, locale: locale).map(Shown.reading) ?? .noReading
        }
        return now.timeIntervalSince(start) < waitsFor ? .waiting : .noReading
    }
}
