import Foundation
import Health
import WorkoutStore

/// Where the heart rate of the workout in progress stands on the phone, for the button in its bar
/// and the card it brings up. `HeartRateSignals.status(at:)` is the one rule for it.
public nonisolated enum HeartRateStatus: Equatable, Sendable {
    /// No button: no Watch with the app to read one, or Apple Health off or not on the phone,
    /// which Settings is the way back from.
    case none
    /// None yet, and it may still come: `isConnected` once the Watch is in the workout.
    case looking(isConnected: Bool)
    case live(HeartRate)
    /// It came, and the newest is too old to be the heart rate now.
    case stopped(HeartRate)
    /// None came while it was looked for, with the Watch in the workout or not.
    case missing(isConnected: Bool)
    /// The person was never asked for what it needs.
    case notSetUp
}

/// What a `HeartRateStatus` is worked out from.
public nonisolated struct HeartRateSignals: Equatable, Sendable {
    /// A Watch is paired, with the app on it.
    var hasWatch = false
    /// Nil until it is first read.
    var access: HealthAccess?
    /// Whether the person was never asked to let the app read heart rate.
    var asksForHeartRate = false
    /// The Watch's mirrored session is up.
    var isConnected = false
    /// When this workout's readings start (`LiveWorkout.heartRateStart`).
    var start: Date
    /// When looking for the heart rate last began: at Start, at launch, as the Watch joined, or
    /// at a tap.
    var soughtAt: Date
    /// The newest reading the Watch sent for this workout, perhaps read before it started.
    public var reading: HeartRate?
    /// The newest of this workout's, whether the Watch sent it or Apple Health had it
    /// (`AppSession.fillHeartRates(at:)`).
    var kept: HeartRate?

    /// How long a first reading is looked for before it is said not to come.
    static let looksFor: TimeInterval = 30

    /// A reading of this workout's beats everything, but for an old one Apple Health alone had,
    /// as after a relaunch, which waits while the Watch's is looked for. With none, whether one
    /// can come at all: never asked, Apple Health refuses the Watch's session, so there is no use
    /// in waiting.
    public func status(at now: Date) -> HeartRateStatus {
        let sent = reading.flatMap { $0.at >= start ? $0 : nil }
        let newest = [sent, kept].compactMap(\.self).max { $0.at < $1.at }
        let canCome = hasWatch && access != .off && access != .unavailable
        if let newest {
            if now < newest.stale {
                return .live(newest)
            }
            if sent != nil || !canCome || now >= lookedUntil {
                return .stopped(newest)
            }
        }
        guard canCome else { return .none }
        guard access != .notAsked else { return .notSetUp }
        guard now >= lookedUntil else { return .looking(isConnected: isConnected) }
        return asksForHeartRate ? .notSetUp : .missing(isConnected: isConnected)
    }

    /// When the status, or the minutes since a last reading, next change by themselves.
    public func nextChange(after now: Date) -> Date? {
        switch status(at: now) {
        case .looking: lookedUntil
        case let .live(reading): reading.stale
        case let .stopped(reading):
            reading.at.addingTimeInterval(Double(reading.minutes(at: now) + 1) * 60)
        case .none, .missing, .notSetUp: nil
        }
    }

    private var lookedUntil: Date {
        max(start, soughtAt).addingTimeInterval(Self.looksFor)
    }
}

extension HeartRateStatus {
    /// The card's title over the chart.
    public var title: String {
        switch self {
        case .looking(isConnected: false): "Connecting to your Watch"
        case .looking(isConnected: true): "Waiting for your heart rate"
        case .none, .live, .stopped, .missing, .notSetUp: "Heart rate"
        }
    }

    /// How VoiceOver reads the button, after "Heart rate, ".
    public func spoken(at now: Date, locale: Locale = .current) -> String {
        switch self {
        case .none: ""
        case .looking: "connecting"
        case let .live(reading): "\(reading.beats.localized(locale)) beats per minute"
        case let .stopped(reading):
            switch reading.minutes(at: now) {
            case 0: "no reading for under a minute"
            case 1: "no reading for 1 minute"
            case let minutes: "no reading for \(minutes.localized(locale)) minutes"
            }
        case .missing: "not available"
        case .notSetUp: "set up"
        }
    }
}

/// What `PhoneLink` knows of where a heart rate comes from.
nonisolated struct HeartRateSource: Equatable {
    var hasWatch = false
    var isConnected = false
    var soughtAt = Date.distantPast
}

extension AppSession {
    /// Whether a workout's heart rate can come at all: a Watch with the app, and Apple Health not
    /// off. Apart from `heartRateSignals`, which every reading changes.
    public var canReadHeartRate: Bool {
        heartRateSource.hasWatch && health.access != .off && health.access != .unavailable
    }

    /// What the workout in progress's heart rate status is worked out from; nil with none.
    public var heartRateSignals: HeartRateSignals? {
        live.map { live in
            HeartRateSignals(
                hasWatch: heartRateSource.hasWatch,
                access: health.access,
                asksForHeartRate: health.asksForHeartRate,
                isConnected: heartRateSource.isConnected,
                start: live.heartRateStart,
                soughtAt: heartRateSource.soughtAt,
                reading: heartRate,
                kept: heartRates.last,
            )
        }
    }

    /// Looks for the heart rate for a while more, asking the Watch into the workout if it isn't
    /// (`PhoneLink`).
    public func lookForHeartRate(at now: Date = .now) {
        lookForHeartRate(at: now, isJustAllowed: false)
    }

    /// Brings up Apple's sheet for what the heart rate needs, and once Health is on looks for it.
    /// The sheet that asks to save workouts asks for heart rate too, and Log's prompt goes with
    /// its answer (`HealthSaving.prompt(logHoldsWorkout:)`). Refused, there is no button.
    public func setUpHeartRate() async {
        if health.access == .on {
            await health.askForHeartRate()
        } else {
            await askToSaveToHealth()
        }
        await health.refreshAsksForHeartRate()
        guard health.access == .on else { return }
        lookForHeartRate(at: .now, isJustAllowed: true)
    }

    private func lookForHeartRate(at now: Date, isJustAllowed: Bool) {
        heartRateSource.soughtAt = now
        onHeartRateSought?(isJustAllowed)
    }
}
