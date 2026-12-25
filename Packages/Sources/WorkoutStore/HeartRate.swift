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
        return beats.localized(locale)
    }

    /// The whole beats a minute the number shows.
    public var beats: Int {
        Int(beatsPerMinute.rounded())
    }

    /// When the reading stops showing, just past `shownFor`.
    public var stale: Date {
        at.addingTimeInterval(Self.shownFor + 0.001)
    }

    /// How long the pages wait for a workout's first reading, the Watch's sensor starting, before
    /// they show none.
    public static let waitsFor: TimeInterval = 15

    /// How far from the phone's own readings one from Apple Health fills in what it missed: past
    /// how long the Watch goes without sending one, half of `shownFor`.
    static let gapFilled: TimeInterval = shownFor / 2

    #if DEBUG
    /// Readings of `beats` as a Watch sends them, for the last two minutes, for a screenshot.
    public static func steady(_ beats: Double, until now: Date) -> [Self] {
        stride(from: -120.0, through: 0, by: 5)
            .map { Self(beatsPerMinute: beats, at: now.addingTimeInterval($0)) }
    }
    #endif

    /// What the pages show of the heart rate.
    public enum Shown: Equatable, Sendable {
        /// A fresh reading's number as it reads, "124", and the beats a minute it is.
        case reading(String, beats: Int)
        /// No reading yet in a workout started under `waitsFor` ago.
        case waiting
        /// No fresh reading: none after the wait, one gone stale, or reading denied, which
        /// comes as none.
        case noReading
    }

    /// What the pages show at `now` for the latest `reading` in a workout started at `start`
    /// (`LiveWorkout.heartRateStart`, not when its time starts): its
    /// number while fresh; waiting while the workout has had none and started under `waitsFor`
    /// ago; else none. A reading gone stale later goes straight to none.
    public static func shown(
        _ reading: Self?,
        startedAt start: Date,
        at now: Date,
        locale: Locale = .current,
    ) -> Shown {
        if let reading, reading.at >= start {
            return reading.shown(at: now, locale: locale)
                .map { .reading($0, beats: reading.beats) } ?? .noReading
        }
        return now.timeIntervalSince(start) < waitsFor ? .waiting : .noReading
    }
}

extension LiveWorkout {
    /// When the wait for the first heart rate starts, and from when a reading is this workout's:
    /// as its first set's "Start in" began, at Start. The workout's time starts only as that
    /// ends (`landingStart(at:)`), so counted from there the wait ran 6 seconds long, and a
    /// reading read during it was dropped. Where the time was already running as "Start in"
    /// began, as for a landing that waited on the phone being unlocked, it is the time's start.
    public var heartRateStart: Date {
        let start = workoutSession.startedAt
        if workoutSession.sets.isEmpty, let count = workoutSession.count, count.startClock > 0 {
            return start
        }
        return start.addingTimeInterval(-Double(Self.startIn) - Self.startInHold)
    }
}
