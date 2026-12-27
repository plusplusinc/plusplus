#if DEBUG
import Foundation
import Health
import Session
import Synchronization
import WorkoutStore

extension LaunchOptions {
    /// Apple Health for this launch. `-seedHealth notAsked|on|off` gives a fake that starts
    /// there, whose ask turns it on, for screenshots of Settings in each state; `live`, the
    /// device's own, whatever the store. Otherwise a launch
    /// from an empty store, as the UI tests start, gets none: the simulator's Health permission
    /// outlives a run, and a test would depend on the one before it.
    static var healthClient: HealthClient? {
        if UserDefaults.standard.string(forKey: "seedHealth") == "live" {
            return .live
        }
        let seeded: HealthAccess? = switch UserDefaults.standard.string(forKey: "seedHealth") {
        case "notAsked": .notAsked
        case "on": .on
        case "off": .off
        default: nil
        }
        if let seeded {
            return FakeHealth(seeded).client
        }
        return resetsStore ? .unavailable : nil
    }

    /// `-seedZones "120,138,155,172"`, with a seeded Health: five zones, each up to one of these
    /// beats a minute and the last with no top.
    nonisolated static var heartRateZones: [HeartRateRange] {
        let tops = (UserDefaults.standard.string(forKey: "seedZones") ?? "")
            .split(separator: ",").compactMap { Int($0) }
        guard !tops.isEmpty else { return [] }
        let lows = [nil] + tops.map { $0 + 1 }
        return zip(lows, tops + [nil]).map { HeartRateRange(low: $0, high: $1) }
    }

    /// `-seedHealthDelay <seconds>`, with a seeded Health: it has a jagged heart rate over every
    /// other day, and takes this long to hand any over, as a phone's own takes a while.
    nonisolated static func healthHeartRates(over window: DateInterval) async throws
        -> [HeartRate]
    {
        guard let delay = UserDefaults.standard.string(forKey: "seedHealthDelay")
            .flatMap(Double.init)
        else { return [] }
        try await Task.sleep(for: .seconds(delay))
        let day = Int(window.start.timeIntervalSinceReferenceDate / 86400)
        return day.isMultiple(of: 2) ? jaggedHeartRates(over: window) : []
    }

    /// `-seedHealthHeartRate YES`, with `-seedLog YES -seedHealth live`: puts a heart rate in the
    /// simulator's Health for every other workout of the log, asking to write it first.
    /// `-seedWatchHeartRate YES`: as if the Watch app had sent this phone a heart rate before.
    static func seedHealth(_ log: [WorkoutSession]) async throws {
        if UserDefaults.standard.bool(forKey: "seedWatchHeartRate") {
            UserDefaults.standard.set(true, forKey: HealthSaving.watchHeartRateKey)
        }
        guard UserDefaults.standard.bool(forKey: "seedHealthHeartRate") else { return }
        try await HealthClient.seed(
            log.enumerated().filter { $0.offset.isMultiple(of: 2) }
                .flatMap { heartRates(of: $0.element) },
        )
    }
}

/// A Health that answers as seeded and removes and saves nothing, handing back a new id for each
/// save.
private final class FakeHealth: Sendable {
    private let access: Mutex<HealthAccess>

    init(_ access: HealthAccess) {
        self.access = Mutex(access)
    }

    var client: HealthClient {
        HealthClient(
            access: { self.access.withLock { $0 } },
            ask: {
                self.access.withLock { access in
                    if access == .notAsked {
                        access = .on
                    }
                }
            },
            remove: { _ in },
            save: { _, _ in HealthSaved(id: UUID(), heartRateEnd: nil) },
            asksForHeartRate: { false },
            askForHeartRate: { },
            asksToAttachHeartRate: { false },
            attachesHeartRate: { false },
            heartRates: { try await LaunchOptions.healthHeartRates(over: $0) },
            heartRateZones: { LaunchOptions.heartRateZones },
        )
    }
}
#endif
