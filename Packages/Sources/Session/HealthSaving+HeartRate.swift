import Foundation
import Health
import OSLog
import WorkoutStore

/// Reading heart rate for the workout in progress, and attaching it to those done. Saving workouts,
/// reading heart rate, and
/// attaching it to them are three permissions; the one sheet that asks to save asks for all.
extension HealthSaving {
    /// The heart rate Health has over `window`: none where reading it was never asked about, and
    /// none where it was refused, or where the read fails.
    func heartRates(over window: DateInterval) async -> [HeartRate] {
        guard await Self.read(client) != .unavailable, await !client.asksForHeartRate()
        else { return [] }
        do {
            return try await client.heartRates(window)
        } catch {
            Logger.session.error("Apple Health's heart rate didn't load: \(error)")
            return []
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

    /// Brings up Apple's sheet for heart rate, once ever on this device, for someone who let the
    /// app save workouts before it asked to attach heart rate to them, and returns whether it
    /// did. Kept as asked just before the sheet goes up, so the app closed under it doesn't bring
    /// it back. Nothing is kept while there is nothing to ask, or once `isRightMoment`, looked at
    /// last, no longer holds.
    ///
    /// The sheet can cost what was allowed before. On iOS 27.3's simulator it can't be swiped
    /// away, and from the moment it is up the app can't read heart rate until it is answered:
    /// closed under it, only a workout with no heart rate coming offers to ask again
    /// (`HeartRateStatus.notSetUp`); answered with Don't
    /// Allow, reading stays off, and only Apple's settings turn it back on.
    func askToAttach(while isRightMoment: () -> Bool) async -> Bool {
        guard !isAsking, !defaults.bool(forKey: Self.askedToAttachKey) else { return false }
        isAsking = true
        defer { isAsking = false }
        await refreshed()
        guard access == .on, await client.asksToAttachHeartRate(), isRightMoment() else {
            return false
        }
        defaults.set(true, forKey: Self.askedToAttachKey)
        await askForHeartRate()
        return true
    }
}

extension AppSession {
    /// Whether the screen after a workout done with the Watch is up and still: the Watch's
    /// heart rate came for it, no trip is under way, and no workout has started since.
    public var showsFinishWithWatch: Bool {
        screen == .finished && trip == nil && !isInProgress
            && finished?.heartRates.isEmpty == false
    }

    /// Asks, once ever, to attach heart rate to the workouts in Apple Health, on the screen after
    /// one done with the Watch, then catches up: allowed, the workout just finished gets its own
    /// (`HeartRateWait`). Refused, workouts go on saving without, and the app can no longer read
    /// heart rate from Health either (`HealthSaving.askToAttach(while:)`).
    public func askToAttachHeartRate() async {
        guard showsFinishWithWatch,
              await health.askToAttach(while: { showsFinishWithWatch })
        else { return }
        catchUpHealth()
    }

    /// Fills what the phone missed of the workout in progress's heart rate, as before a relaunch
    /// or with the Watch out of reach, from Apple Health. Only where reading was asked about
    /// before: it never asks.
    public func fillHeartRates(at now: Date) async {
        guard let id = workoutSession?.id, let start = live?.heartRateStart, now > start
        else { return }
        let read = await health.heartRates(over: DateInterval(start: start, end: now))
        guard workoutSession?.id == id else { return }
        heartRates.fillGaps(from: read.filter { $0.at >= start && $0.at <= now })
    }
}
