import Foundation
import Health
import OSLog
import WorkoutStore

/// What Apple Health has of a finished workout's heart rate, as its page in Log shows it.
public enum HealthHeartRate: Equatable, Sendable {
    /// Nothing to show: none was recorded, or the person said no, which Health doesn't tell apart.
    case nothing
    /// Never asked to read it, with a Watch that has some to show: the page offers to.
    case offers
    /// Kept only while the page is up: never stored, logged, or sent.
    case readings([HeartRate])
}

/// Reading heart rate for the workouts already done. Saving workouts, reading heart rate, and
/// attaching it to them are three permissions; the one sheet that asks to save asks for all.
extension HealthSaving {
    /// Notes that the Watch app has sent this phone a heart rate, so asking for more is worth it.
    /// Only that it has: no reading is kept.
    func noteWatchHeartRate() {
        guard !defaults.bool(forKey: Self.watchHeartRateKey) else { return }
        defaults.set(true, forKey: Self.watchHeartRateKey)
    }

    /// The heart rate Health has over `window`, or whether to offer to ask for it: only with the
    /// sheet for saving already answered, as that one asks for heart rate too, and only once a
    /// Watch has sent some. A read that fails shows nothing, as one with no data does.
    func heartRate(over window: DateInterval) async -> HealthHeartRate {
        let access = await Self.read(client)
        guard access != .unavailable else { return .nothing }
        guard await !client.asksForHeartRate() else {
            let hasWatch = defaults.bool(forKey: Self.watchHeartRateKey)
            return hasWatch && access != .notAsked ? .offers : .nothing
        }
        do {
            let readings = try await client.heartRates(window)
            return readings.isEmpty ? .nothing : .readings(readings)
        } catch {
            Logger.session.error("Apple Health's heart rate didn't load: \(error)")
            return .nothing
        }
    }

    /// Reads whether asking to read heart rate would bring Apple's sheet up.
    public func refreshAsksForHeartRate() async {
        let asks = await client.asksForHeartRate()
        if asks != asksForHeartRate {
            asksForHeartRate = asks
        }
    }

    /// Reads the person's zones. A read that fails leaves none, as those of the last may no longer
    /// be theirs, or allowed; one called off, as by a sheet closing, changes nothing.
    public func refreshHeartRateZones() async {
        var zones: [HeartRateRange] = []
        do {
            zones = try await client.heartRateZones()
        } catch {
            Logger.session.error("Apple Health's heart rate zones didn't load: \(error)")
        }
        guard !Task.isCancelled, zones != heartRateZones else { return }
        heartRateZones = zones
        onHeartRateZones?()
    }

    /// Brings up Apple's sheet for heart rate alone.
    func askForHeartRate() async {
        do {
            try await client.askForHeartRate()
        } catch {
            Logger.session.error("Apple Health's heart rate ask didn't come up: \(error)")
        }
    }
}

extension AppSession {
    /// What Apple Health has of the heart rate through `workoutSession`, start to end.
    public func healthHeartRate(of workoutSession: WorkoutSession) async -> HealthHeartRate {
        guard let end = workoutSession.endedAt, end > workoutSession.startedAt else {
            return .nothing
        }
        return await health.heartRate(
            over: DateInterval(start: workoutSession.startedAt, end: end),
        )
    }

    /// Fills what the phone missed of the workout in progress's heart rate, as before a relaunch
    /// or with the Watch out of reach, from Apple Health. Only where reading was asked about
    /// before: it never asks, nor offers to.
    public func fillHeartRates(at now: Date) async {
        guard let id = workoutSession?.id, let start = live?.heartRateStart, now > start,
              case let .readings(read) = await health.heartRate(
                  over: DateInterval(start: start, end: now),
              ),
              workoutSession?.id == id
        else { return }
        heartRates.fillGaps(from: read.filter { $0.at >= start && $0.at <= now })
    }

    /// Asks to read heart rate, and to attach it, from the page of a workout that has none to show
    /// (`HealthHeartRate.offers`).
    public func askForHeartRate() async {
        await health.askForHeartRate()
    }
}
